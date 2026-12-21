# 8. SurfaceFlinger crashed when the GPU ran out of contiguous memory

## Symptom

On the first boot of a new image, right as the setup wizard finished, SurfaceFlinger died with a segfault in Mesa:

```
signal 11 (SIGSEGV), code 1 (SEGV_MAPERR), fault addr 0x0
Cause: null pointer dereference
      #00 pc 002a4a64  /vendor/lib/dri/gallium_dri.so (update_textures+648)
      #01 pc 002a14b5  /vendor/lib/dri/gallium_dri.so (st_validate_state+536)
```

With the build's symbols, the crash is at `st_atom_texture.c:183`, `tmpl = *sampler_views[unit];`, in the loop over external textures, which is how SurfaceFlinger draws every layer. The sampler view was NULL because the texture couldn't be validated. 0.95 s earlier the kernel had logged the reason:

```
[  229.997598] [drm:vc4_bo_create] *ERROR* Failed to allocate from CMA:
```

The GPU had 235 MB of buffers out of 320 MB of CMA.

## Why CMA matters so much here

The Pi 3's GPU has no MMU. Every graphics buffer, from SurfaceFlinger's layers to each app's windows, has to be physically contiguous, so vc4 takes all of them from the CMA region. When CMA runs out, buffer allocations fail, and Mesa doesn't handle a missing texture gracefully.

## What I searched first

- The history of `st_atom_texture.c` in Mesa since 20.3.3. The loop is unchanged in `main` (now inside `st_add_yuv_plane_views`), still without a NULL check, and the vc4 driver doesn't tolerate a NULL view either (`write_texture_p0`). There is no clean exit in Mesa when GPU memory runs out.
- The Pi 3 trees from lineage-14.1 to 17.1: 15.1 used `cma-256`, 17.1 `cma=320M` with `gpu_mem=128`.
- raspberry-vanilla, which ships no wallpaper of its own and doesn't set `gpu_mem`.

## Where the memory went

The biggest single buffer at rest was the wallpaper: a 1920x1920 surface, 14 MB of contiguous memory. The screen is 1366x768 at density 160, so its smallest width is 768 dp, and Android picked Lineage's square PNG from `drawable-sw720dp-nodpi`. SystemUI also uploads it as a texture, and the wizard's last screen makes its own copy.

## The fix

- A 1920x1080 wallpaper, a centered crop of the same Lineage artwork ([commit](https://github.com/Erica4fr/android_device_brcm_rpi3/commit/f9b0732)). It had to be a product overlay. Soong applies product overlays after device overlays, and `lineage_rpi3.mk` inherits Lineage's `common.mk` before `device.mk`, so as a device overlay Lineage's square image still won. I found that out by looking inside the built APK after the first try.
- `cma=384M` instead of 320 MB ([commit](https://github.com/Erica4fr/android_device_brcm_rpi3/commit/7dc479b)). Free CMA is lent to regular allocations while the GPU doesn't need it, so the larger region costs little.

## Result

A load script (`prueba-cma.sh`) opened six apps, the recents screen and the wizard's last screen, three times in a row, and logged the GPU's buffers and free CMA:

| | Peak GPU buffers | Lowest free CMA |
|---|---|---|
| Before | 170–183 MB | 104–120 MB |
| After | 110–172 MB | 191–250 MB |

The wallpaper surface went from 14.4 to 8.1 MB, `MemAvailable` stayed at 392 MB, and no app was killed for memory. [`check-image.sh`](../scripts/check-image.sh) gained two checks: the CMA size in `cmdline.txt` and the height of the wallpaper PNG inside `framework-res.apk`. The helper that reads the PNG height was tested against the new APK, the old one and a missing file.

If CMA ran out anyway, SurfaceFlinger would still crash; the real fix for that belongs in Mesa and vc4 upstream.
