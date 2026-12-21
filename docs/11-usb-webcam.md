# 11. USB webcams: four layers between the camera and a photo

## Symptom

The image had no camera support. With a Logitech C525 plugged in, the kernel's UVC driver created `/dev/video0`, but Android never listed a camera, and the Camera app had nothing to open.

## What I searched first

- The lineage-15.1 and 16.0 branches for the Pi 3: nothing, since KonstaKANG's camera support lived in the private `vendor/konstakang` tree.
- raspberry-vanilla, which uses AOSP's external camera provider with its own `external_camera_config.xml` and media profiles.
- The history of the Camera2 app and of `CameraProviderManager.cpp` in LineageOS 18.1 to 20.0, once those layers broke.

## Layer 1: a provider for external cameras

Android 10 already includes a HAL for USB cameras, the external camera provider. It only had to be built and declared: `android.hardware.camera.provider@2.4-external-service` with the `-impl` library it loads, `ICameraProvider external/0` in the vendor manifest, and the `android.hardware.camera.external` feature ([commit](https://github.com/Erica4fr/android_device_brcm_rpi-common/commit/589d25c)). Without a configuration file it offers 640x480 at 30 fps, 720p at 7.5 and 1080p at 5.

## Layer 2: the Camera app only knew front and back cameras

With a camera listed, the Camera app still said it couldn't connect: it only looks for cameras facing front or back, and a USB camera reports `LENS_FACING_EXTERNAL`. AOSP fixed this for Android 11 in Camera2 (`d66d2cfcf2a2`, "Add external camera support", by Patrick Pun of Broadcom), so I backported it with the original authorship ([commit](https://github.com/Erica4fr/android_packages_apps_Camera2/commit/3f2275f)). One part needed adapting: in this version, `SetActivitiesCameraReceiver` disabled the app's launcher at every boot when the webcam showed up after `BOOT_COMPLETED`.

## Layer 3: the preview needed buffers gralloc wouldn't allocate

```
E GraphicBufferAllocator: Failed to allocate (1280 x 720) layerCount 1 format 842094169 usage 20130: 3
```

Format 842094169 is YV12, and usage `0x20130` includes the camera flags. The vc4 backend of minigbm didn't allow camera use for any format. I added `BO_USE_CAMERA_READ | BO_USE_CAMERA_WRITE` to NV12 and YV12, and `R8` for the JPEG output (`HAL_PIXEL_FORMAT_BLOB`), the way the i915 and mediatek backends in the same tree do ([commit](https://github.com/Erica4fr/android_external_minigbm/commit/38478fa)).

## Layer 4: some boots lost the camera

With all that, preview and photos worked, but after some boots the camera was gone again until a reboot. `cameraserver` had logged:

```
Bad provider state! Should not be here on a non-lazy HAL!
```

The external provider reports its cameras through a callback, and it does so from inside `setCallback()`. When that happened while `cameraserver` was still in `ProviderInfo::initialize()`, adding the device failed, because `cameraserver` hadn't stored the provider's interface yet. Restarting only `cameraserver` with the webcam present reproduced it every time.

AOSP fixed this race for Android 11 in `394ad70e9e23` (Shuzhen Wang): status callbacks that arrive before `initialize()` finishes are cached and replayed at the end. The code around it had changed too much to cherry-pick, so I ported it by hand with the original authorship and forked `frameworks/av` for it ([commit](https://github.com/Erica4fr/android_frameworks_av/commit/6bf4a7b)).

## Result

The preview works (the webcam was pointed at a laptop screen) and photos save at 1920x1080. Restarting `cameraserver` with the webcam present, the old code ended with 0 cameras 3 times out of 3, and the fixed one with 1 camera 5 times out of 5. After a full reboot, 1 camera.

One problem remains: the Camera app crashed once in about 195 photos, inside Mesa's vc4 driver, right after saving a picture. The nested YUV blit that refreshes a shadow texture reaches `vc4_emit_state` with no job. A trap that dumps a ring buffer on that condition ran through two long sessions without catching it again.

## Later: two crashes that didn't have to happen

With no camera available, for example with the webcam unplugged, the Camera app crashed on launch:

```
java.lang.ArrayIndexOutOfBoundsException: length=0; index=0
    at ...AndroidCameraAgentImpl$AndroidCameraDeviceInfo.getCharacteristics
    at com.android.camera.CaptureModule.getFacingFromCameraId
```

The app already shows an error and closes when it finds no camera, but it asked for camera 0's characteristics one line earlier, and the portability layer indexes its list without a bounds check. AOSP's current Camera2 has the same code. Now `getCharacteristics()` returns null for a camera that doesn't exist, and the app reaches its own error ([commit](https://github.com/Erica4fr/android_packages_apps_Camera2/commit/19d4fae)). To test it, I set `/dev/video0` to mode 000 so the provider started without seeing the webcam. The old app crashed 2 times out of 2 and the new one 0 times.

If `cameraserver` died with the preview open, the external camera provider aborted too:

```
Abort message: 'Failed HIDL return status not checked: Status(EX_TRANSACTION_FAILED): 'DEAD_OBJECT: ''
```

`notifyShutter()` and `notifyError()` ignored the result of `mCallback->notify()`, and a failed HIDL return that nobody checks aborts when it is destroyed. AOSP's HIDL implementation still does this up to `main`. Checking the result and logging it, as `processCaptureResult()` already did, fixed it ([commit](https://github.com/Erica4fr/android_hardware_interfaces/commit/ba5c231)). Killing `cameraserver` during the preview twice in a row, the provider kept its PID, left no tombstone, and the camera reconnected.
