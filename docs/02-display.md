# 2. No picture, then a GPU out of memory

## The composer gave up on every display

With `/boot` fixed, Android booted further but never showed the boot animation. The composer log explained why:

```
E hwc-drm-device: Could not find a suitable encoder/crtc for display 1
E hwc-drm-device: Failed CreateDisplayPipe 44 with -19
E hwc-resource-manager: Failed to initialize any displays
```

The `vc4-kms-v3d` overlay always enables the composite video encoder (VEC). On the Pi 0 to 3, HDMI and VEC share the same pixel valve, so once drm_hwcomposer gives that CRTC to HDMI there is none left for Composite-1. `DrmDevice::Init` stops at the first error, so no display at all gets set up. The composer never registered `IComposer/default`, SurfaceFlinger waited forever, and the system_server watchdog kept killing it.

I added a `nocomposite` parameter to the overlay, with the same name newer versions of the Raspberry Pi overlay use, and turned it on in `config.txt`. `IComposer/default` then registered 17 s into the boot.

- kernel: [`overlays: vc4-kms-v3d: Add nocomposite parameter`](https://github.com/Erica4fr/android_kernel_brcm_rpi/commit/f18ae17)
- rpi3: [`Disable composite output`](https://github.com/Erica4fr/android_device_brcm_rpi3/commit/a1111a0)

## Services that crashed in a loop

The next boots reached the home screen but kept crashing services whose HALs had also been in the private repository:

- `keystore` aborted with `no viable keymaster device found`. The fix was the software keymaster, as on the emulator ([commit](https://github.com/Erica4fr/android_device_brcm_rpi-common/commit/bb2b7d8)).
- `audioserver` crashed in `AudioFlinger::AudioFlinger()` without any audio HAL. A generic stub was enough to start ([commit](https://github.com/Erica4fr/android_device_brcm_rpi-common/commit/3af077e)); real audio came later.
- The Go profile's feature list left out app widgets, so Trebuchet crashed, and declared Bluetooth and SIP, so their services crashed. I fixed the list ([commit](https://github.com/Erica4fr/android_device_brcm_rpi-common/commit/9d29805)).

## The GPU ran out of contiguous memory

At the TV's native 1366x768, things broke after a couple of minutes:

```
[  135.478287] [drm:vc4_bo_create] *ERROR* Failed to allocate from CMA:
[  135.556173] vc4_v3d 3fc00000.v3d: Failed to allocate memory for tile binning: -12. You may need to enable CMA or give it more memory.
W libEGL  : eglInitialize(0x9651d000) failed (EGL_NOT_INITIALIZED)
F OpenGLRenderer: Failed to choose config, error = EGL_NOT_INITIALIZED
```

There were two separate causes:

- **Nothing read `resolution.txt`.** The boot partition ships it, but the code that applied it was private. A small script now reads it and sets `debug.drm.mode.force`, which drm_hwcomposer already supports, before the composer starts ([commit](https://github.com/Erica4fr/android_device_brcm_rpi3/commit/57554d1)).
- **V3D gave its memory back every time it went idle.** On kernel 4.19, `vc4_v3d_runtime_suspend` frees the 16 MB binner buffer after 40 ms of idle time, and resume allocates it again as one contiguous block. Once CMA is fragmented, that allocation fails and Mesa can't open the GPU anymore. Linux 5.2 fixed it by keeping the buffer. Here, writing `on` to the device's `power/control` keeps V3D active, so the buffer is allocated only once ([commit](https://github.com/Erica4fr/android_device_brcm_rpi3/commit/262f264)).

With both changes the TV runs at its native mode. In the latest build, 177 MB of the 320 MB CMA area are free after boot, and nine saved boots show no binning errors.

## Living with a TV

- The navigation bar was off by default, which left a mouse on a TV with no way to go back or home ([commit](https://github.com/Erica4fr/android_device_brcm_rpi-common/commit/4281619)).
- Phone defaults turned the screen off after a minute and added a lock screen. Each HDMI off and on cycle also risked a vc4 stall, so the screen now stays on ([commit](https://github.com/Erica4fr/android_device_brcm_rpi-common/commit/ac33b70)).
- The Pi has no usable suspend. Android tried every minute or two and stalled the whole system 14 times in 766 s, so the board now holds a wakelock ([commit](https://github.com/Erica4fr/android_device_brcm_rpi3/commit/547c499)).
