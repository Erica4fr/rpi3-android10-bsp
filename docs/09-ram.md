# 9. 129 MB of RAM the kernel never used

## Symptom

On the first boot of an image, the setup wizard hit an ANR. At that moment `kswapd0` was at 29 % CPU, the SD card at 33 % I/O wait, and `system_server` had taken 2859 major page faults: Android was short of memory and paging code back in from the card.

The load script from [case 8](08-cma.md), now also logging `/proc/vmstat`, showed there was no good trade-off with the memory Android had. With 384 MB of CMA, `kswapd` scanned 216 to 234 thousand pages per round. With 320 MB, free CMA shrank on every round (114, then 91, then 77 MB), the same slide that ended in the crash of case 8.

## Where the memory went

`MemTotal` was 756 MB on a board with 1 GB. Two things took the rest:

- **The kernel's memory split.** The kernel was built without `CONFIG_HIGHMEM` and with the default 3G/1G split, which leaves room for 767 MB of low memory. The firmware handed it 896 MB, so the top 129 MB were simply never used, in every image, not only the debug ones. The debug images also passed `mem=767M`, but only to keep the last megabyte free for the ramoops panic log.
- **The GPU firmware's share.** `gpu_mem=128` set aside 128 MB for the VideoCore firmware. With the `vc4-kms-v3d` driver, the firmware only needs memory for audio; the camera and hardware video decoding, which would use it, aren't in use.

## What I searched first

- Raspberry Pi's `bcm2709_defconfig` in `rpi-4.19.y`, `rpi-5.10.y` and `rpi-6.1.y`. It uses `VMSPLIT_2G`, which gives each process only 2 GB of address space, tight for Android.
- The kernel's `VMSPLIT_3G_OPT` option, described as a "3G/1G user/kernel split, for full 1G low memory".
- The `reserved-memory/ramoops.txt` binding in 4.19, to keep the panic log without `mem=`.
- raspberry-vanilla's `config.txt`, which doesn't set `gpu_mem`.

## The fix

- `CONFIG_VMSPLIT_3G_OPT=y` ([commit](https://github.com/Erica4fr/android_kernel_brcm_rpi/commit/f79c4eb05)). `PAGE_OFFSET` moves to `0xB0000000`: each process keeps 2.75 GB of address space and all of the RAM becomes low memory.
- The ramoops region as a `reserved-memory` node in the device tree, at the same address (`0x2ff00000`, 1 MB) ([commit](https://github.com/Erica4fr/android_kernel_brcm_rpi/commit/f94b19991)). The debug script no longer adds `mem=767M` or the `ramoops.*` options ([commit](https://github.com/Erica4fr/rpi3-android10-bsp/commit/66c2dba)).
- `gpu_mem=64` ([commit](https://github.com/Erica4fr/android_device_brcm_rpi3/commit/48d83f9)).

## Result

- `MemTotal` went from 756 to 886 MB with the new kernel, and to 951 MB with `gpu_mem=64`. `MemAvailable` went from 392 to 491 MB.
- The same load script, with all the RAM and 384 MB of CMA: `kswapd` scanned 7 to 27 thousand pages per round (it was 216 to 234 thousand), with 10 to 13 thousand major faults and at least 149 MB of free CMA. That's better than either split with 767 MB.
- A panic triggered with sysrq reset the board by itself (`kernel_panic,sysrq`) and left `console-ramoops-0` and `dmesg-ramoops-*` with the whole oops, so the panic log still works without the RAM cap.
- With `gpu_mem=64`, the test MP3 still played on the TV over HDMI and on headphones from the jack. Both outputs go through the firmware's audio service, the one user of that memory left.
- [`check-image.sh`](../scripts/check-image.sh) gained four checks for the memory layout ([commit](https://github.com/Erica4fr/rpi3-android10-bsp/commit/1e09ac8)). The three that read the image fail on the previous image.

If hardware video decoding is ever enabled, it runs on the firmware and will probably need `gpu_mem=128` again.
