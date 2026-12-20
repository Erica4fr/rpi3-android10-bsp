# 6. Video: a missing buffer format, then a missing directory

## Symptom

With the audio HAL and the codec list in place, music played, but every video failed before the first frame. `screenrecord` failed too, with `Encoder failed (err=-38)`. Two separate problems were stacked on top of each other.

## What I searched first

- The same minigbm backend (`vc4.c`) in newer branches of lineage-rpi's minigbm (18.1 and 20.0), and how the mediatek, rockchip and i915 backends in the same tree handle YUV.
- The history of upstream drm_hwcomposer, once the build broke.
- Other Android 10 boards built on Mesa and drm_hwcomposer. Linaro's Dragonboard 845c sets `BOARD_VNDK_VERSION := current`.
- AOSP's VNDK documentation, for what breaks when a board turns it on.

## Layer 1: gralloc couldn't allocate YUV buffers

```
E [minigbm:gralloc0.cc(144)]: Unsupported combination -- HAL format: 35, HAL usage: 2304, drv_format: 9999, use_flags: 32
E [minigbm:gralloc0.cc(144)]: Unsupported combination -- HAL format: 842094169, HAL usage: 2355, drv_format: 9997, use_flags: 2592
E C2SoftAvcDec: fetchGraphicBlock for Output failed with status 22
```

The software decoder asks for Android's flexible YUV format (`HAL_PIXEL_FORMAT_YCbCr_420_888`, 35) and for YV12. The vc4 backend in minigbm 17.1 couldn't translate the first to a real format, and it didn't declare the second. Newer minigbm resolves flexible YUV to NV12, and the other backends list `DRM_FORMAT_YVU420_ANDROID` as a texture format. I did both in vc4.c ([commit](https://github.com/Erica4fr/android_external_minigbm/commit/4e88f06)).

## Layer 2: the decoder couldn't load the graphics mapper

With buffers allocating, the decoder got one step further and its process aborted:

```
E vndksupport: Could not load /vendor/lib/hw/android.hardware.graphics.mapper@2.0-impl.so from sphal namespace: dlopen failed: library "android.hardware.graphics.mapper@2.0.so" not found.
F DEBUG   : pid: 281, tid: 377, name: mediaswcodec  >>> media.swcodec <<<
F DEBUG   : Abort message: 'gralloc-mapper is missing'
```

In Android 10 the software codecs run inside the `com.android.media.swcodec` APEX, which has its own linker configuration. It loads the graphics mapper through a `sphal` namespace that only searches `/odm/lib`, `/vendor/lib` and `/system/lib/vndk-sp-29`. The mapper's dependencies live in `/system/lib`. A board with the full VNDK installs copies in `vndk-sp-29`, but this tree was built as "VNDK lite" (`ro.vndk.lite=true`), and that directory didn't exist.

## Confirming the cause before changing the build

Turning on the full VNDK touches every vendor module, so I first checked the theory cheaply. A small script followed the dependencies of the mapper and the gralloc with `readelf` and listed the ones the `sphal` namespace couldn't see: 13 libraries, such as `android.hardware.graphics.mapper@2.0.so`, `libhidlbase.so`, `libc++.so` and `libdrm.so`. I copied those 13 into `/system/lib/vndk-sp-29` by hand on the board, and the video played: 132 frames, 3 dropped.

## The fix: the full VNDK

`BOARD_VNDK_VERSION := current` in `rpi-common` ([commit](https://github.com/Erica4fr/android_device_brcm_rpi-common/commit/83fa262)). One module broke: drm_hwcomposer included `ui/Gralloc.h`, which vendor code can't see under the full VNDK. Roman Stratiienko had already removed that code upstream (commit `f0b3e286`, "Stop importing native_handle_t into the mapper"), so I backported it and kept him as the author ([commit](https://github.com/Erica4fr/android_external_drm_hwcomposer/commit/4a1584c)).

The board is flashed from another computer, so a broken image costs a round trip. Before handing it over I checked it from the build output:

- A script went through all 98 vendor binaries and the 7 same-process HALs (EGL and the Mesa DRI drivers, gralloc, the mapper). For each one, it checked that every dependency is in `/vendor/lib`, LLNDK or VNDK-SP for the same-process ones, or VNDK-core for the rest. It found nothing. Removing `libc++.so` from its VNDK-SP list made it flag dozens of binaries, so it does catch problems.
- [`check-image.sh`](../scripts/check-image.sh) passed all 28 checks, including a new one for the mapper in `vndk-sp-29`.

## Result

The image boots with `ro.vndk.version=29`. The serial console and the Android log show no linker errors (`CANNOT LINK`, `dlopen failed`) and no tombstones. An H.264 640x480 video with AAC audio plays in the Gallery, with 16 dropped frames out of 267 on the first boot, while the system was still optimizing apps.

The Pi 3 has a hardware H.264 decoder; using it would need a Codec2 HAL in vendor, which the full VNDK now makes possible. That is not done yet.
