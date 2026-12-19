# 4. Switching TV inputs restarted Android

## Symptom

One boot took 113 s to reach the home screen instead of about 70. Nothing looked wrong on the TV afterwards.

## Serial console

By then I had a serial console: a PL2303 USB-TTL adapter on the Pi's GPIO14 (pin 8) and ground (pin 14), at 115200 8N1. A multimeter showed 4.77 V on the adapter's TX line, too much for the Pi's 3.3 V GPIO, so only the receive line is connected. That is enough to read the kernel console from the first line.

The capture of the slow boot had two clues:

```
[    5.934342] [drm] Cannot find any crtc or sizes
[    6.957242] [drm] Cannot find any crtc or sizes
[   17.861965] vc4-drm soc:gpu: fb0: DRM emulated frame buffer device
```

In the other eight saved boots, the framebuffer came up at about 5 s. Here HDMI looked disconnected for the first 17 s. Then, around 60 s, the framework restarted from scratch. The Android log of that boot showed why:

```
I hwc-drm-two: Unplug event @18446744073650259404 for connector 29 on display 0
E HWComposer: presentAndGetReleaseFences: present failed for display 0: NoResources (6)
F libc    : Fatal signal 11 (SIGSEGV), code 1 (SEGV_MAPERR), fault addr 0x1c in tid 240 (surfaceflinger), pid 240 (surfaceflinger)
E AndroidRuntime: java.lang.IllegalArgumentException: Can't remove the primary display.
F SurfaceFlinger: Missing internal display after registering composer callback.
```

## Cause

The TV had been on another input and was switched over while the Pi booted. When a TV switches inputs, it drops the HDMI hot plug detect line. vc4 polls the connector every 10 s, saw it disconnected, and drm_hwcomposer reported the primary display as unplugged. Android 10 can't handle that: SurfaceFlinger crashes in `postComposition`, system_server throws `Can't remove the primary display`, and while HPD stays low, every new SurfaceFlinger aborts at startup.

## Fix

`video=HDMI-A-1:1280x720@60D` at the end of `cmdline.txt`. The `D` sets `connector->force`, so the poll skips the connector and Android never loses its display, whatever the TV does. Two details matter:

- It has to be the last `video=` on the command line, because the firmware prepends one of its own and the last one wins.
- The full form is required. This kernel's `video=` parser reads a lone `D` as a mode name and doesn't force anything.

[Commit](https://github.com/Erica4fr/android_device_brcm_rpi3/commit/c35ecfa)

## Result

The kernel log shows `[drm] forcing HDMI-A-1 connector on`. With the home screen up, I switched the TV to another input for about 30 s and back: no unplug event, a single system_server for the whole boot, and the home screen still there. The boot took 72 s.
