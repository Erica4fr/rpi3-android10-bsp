# 15. Video never reached a vc4 overlay plane

## Background

Early on, after a video played, the display stalled (`flip_done timed out`) until a cold boot. I blamed the video's YUV layer being scanned out on an overlay plane, and switched overlay planes off so SurfaceFlinger composed everything on the GPU. Later I came back with two upstream vc4 patches from Dom Cobley of Raspberry Pi as candidates for the stall, and the first thing I checked was whether the video really went to an overlay. It never had.

## What I searched first

- Both candidates. `eb9dfdd1ed40` lowers the PixelValve's FIFO threshold on the Pi 0-3 HVS: "Displaying the video overlay during a playback with Kodi on an RPi3 seems to be a great solution with a failure rate around 50%". `1330d28d7529` removes `ABORT_ON_EMPTY`, which the 4.19 driver doesn't use.
- The history of drm_hwcomposer's `BufferInfoMinigbm.cpp` and `DrmGenericImporter.cpp` on freedesktop's GitLab.
- The changes to `vc4_plane.c` upstream after 4.19.

## Layer 1: every scaled layer went to the GPU

With overlays back on, `dumpsys SurfaceFlinger` put the 848x480 video, stretched to the 1366x768 screen, in `CLIENT` composition. `vendor.hwc.drm.scale_with_gpu=1`, set since the tree's first commit, sends every layer that needs scaling to the GPU, and a video almost always does. The stall had happened with this property on, so the video was never on an overlay plane; the log of that session matches running out of CMA ([case 8](08-cma.md)) instead.

## Layer 2: the composer couldn't import the video buffers

With `scale_with_gpu=0`, the composer tried, and failed:

```
E hwc-platform-drm-generic: could not create drm fb -22
```

then, one fix later:

```
E hwc-platform-drm-generic: Multiplanar FBs are not supported by this version of composer
```

A YV12 buffer has three planes. drm_hwcomposer's minigbm reader only passed plane 0 to `drmModeAddFB2`, and its importer refused buffers whose planes came with different file descriptors, which is how minigbm hands them out. Roman Stratiienko had fixed both upstream:

- `6e6a93a7`, which passes every plane. Android 10's minigbm handle has no `num_planes` or `format_modifier`, so the backport walks `base.numFds` and rebuilds each 64-bit modifier from its two 32-bit halves ([commit](https://github.com/Erica4fr/android_external_drm_hwcomposer/commit/24b5078)).
- `67c05425`, which imports each plane's descriptor; it applied as is ([commit](https://github.com/Erica4fr/android_external_drm_hwcomposer/commit/3a8642c)).

The video layer became `DEVICE`, on `plane-20` in YV12, scaled by the HVS.

## Layer 3: green artifacts as the video closed

Watching the TV, green artifacts flashed in the last second of every video. Screenshots were clean, since SurfaceFlinger draws those on the GPU. Reading the DRM state as fast as possible during the close animation showed the video sliding down off the screen, cropped from below, on a new plane every frame:

```
    166 plane-20 crtc-pos=1356x767+5+0  src-pos=848.000000x480.000000+0.000000+0.000000
      2 plane-21 crtc-pos=1356x767+5+0  src-pos=848.000000x480.000000+0.000000+0.000000
      1 plane-22 crtc-pos=1356x736+5+32 src-pos=848.000000x461.000000+0.000000+0.000000
      1 plane-23 crtc-pos=1356x681+5+87 src-pos=848.000000x426.000000+0.000000+0.000000
```

Each plane with vertical scaling takes a piece of the HVS's line buffer (LBM). The 4.19 driver handed it out in pixels, but on the Pi 0-3 HVS each LBM address covers two pixels, so from the second scaled plane on, the pieces landed at the wrong addresses, some of them outside the memory. Dom Cobley's `78e5330329ee` ("Correct lbm size and calculation") describes exactly that, "partial corruption ... of vertically scaled images ... with more layers" ([commit](https://github.com/Erica4fr/android_kernel_brcm_rpi/commit/ee8ca2868)). The artifacts were gone after it.

The FIFO patch never reproduced here, with or without the other fixes, maybe because 1366x768 needs far less bandwidth than the 1080p in its report. It went in as a precaution, saying so in the commit ([commit](https://github.com/Erica4fr/android_kernel_brcm_rpi/commit/40db3b50a)).

## Result

`use_overlay_planes=1` and `scale_with_gpu=0` ([commit](https://github.com/Erica4fr/android_device_brcm_rpi3/commit/2c247c3)). During 8 s of the same full-screen video:

| | GPU interrupts per second | SurfaceFlinger CPU | Total CPU |
|---|---|---|---|
| Composed on the GPU | ~304 | 16–17 % of a core | 25–31 % |
| Video on an overlay plane | 0 | 8–9 % of a core | 21–22 % |

Eight playbacks and five rounds of Settings, the notification shade and the launcher showed no `flip_done`, no composer errors and no crashes.
