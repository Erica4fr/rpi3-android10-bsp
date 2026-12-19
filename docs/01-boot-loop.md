# 1. Rainbow screen and a reboot loop

## Symptom

The first image built from the public tree showed the firmware's rainbow square and then reset the board, over and over. Nothing else ever reached the screen, and the Pi 3 has no USB device mode for adb.

## Getting a console

`lineageos_rpi3_defconfig` has no `CONFIG_VT`, so the kernel had no text console on HDMI. I added a config fragment with VT and the framebuffer console, loaded through `TARGET_KERNEL_ADDITIONAL_CONFIG`.

The first kernel built that way still had no console. Its `.config` didn't contain the fragment's options, and `zImage` hadn't even been rebuilt. Since Android 10, the build only lets scripts use the tools in its own PATH, where `cp` is toybox's, and toybox's `cp` has no `-T`. `merge_config.sh` printed `cp: Unknown option T`, never wrote the merged config, and the build finished successfully anyway. Writing the file with a shell redirection fixed it.

With `console=tty1` in `cmdline.txt`, and the boot filmed with a phone, the failure was finally readable:

```
init: [libfs_mgr]__mount(source=/dev/block/mmcblk0p1,target=/boot(missing),type=vfat)=-1: No such file or directory
init: Failed to mount /boot: No such file or directory
init: Failed to mount required partitions early ...
init: Reboot ending, jumping to kernel
```

## Cause

The `android-sdcard` device tree overlay tells first stage init to mount `/boot`, `/system` and `/vendor`, none of them marked `nofail`. The system image (system-as-root) has no `/boot` directory, and nothing in the public tree creates one. It most likely came from the private repository.

## Fix

- `BOARD_ROOT_EXTRA_FOLDERS := boot` creates the directory in the system image.
- `e2fsdroid` then refused to build `system.img` without a SELinux label for the new directory (`set_selinux_xattr: ... searching for label "/boot"`). The tree had no sepolicy of its own, so it got a first `sepolicy/file_contexts` with `/boot u:object_r:rootfs:s0`.

The next boot hit a gap of the same kind. `/data` was mounted from `/dev/block/by-name/userdata`, a link nothing creates: the SD card uses MBR, its partitions have no names, and Android 10 init only makes `by-name` links for named partitions. Mounting `/dev/block/mmcblk0p4` matches how the overlay already refers to the other three partitions.

Commits:

- kernel: [`kconfig: merge_config: Don't rely on cp -T`](https://github.com/Erica4fr/android_kernel_brcm_rpi/commit/3663cf2)
- kernel: [`ARM: configs: Add lineageos_rpi3_debug.config`](https://github.com/Erica4fr/android_kernel_brcm_rpi/commit/212bff2)
- rpi3: [`Add debug kernel config fragment`](https://github.com/Erica4fr/android_device_brcm_rpi3/commit/d3eb4ac)
- rpi-common: [`Create /boot mount point`](https://github.com/Erica4fr/android_device_brcm_rpi-common/commit/60860f5)
- rpi3: [`Mount userdata by device path`](https://github.com/Erica4fr/android_device_brcm_rpi3/commit/8899493)

## Result

First stage mounts `/boot`, and Android goes on to mount `/data`:

```
[    6.844630] init: [libfs_mgr]__mount(source=/dev/block/mmcblk0p1,target=/boot,type=vfat)=0: Success
```

The build also needed `USE_XML_AUDIO_POLICY_CONF := 1` ([commit](https://github.com/Erica4fr/android_device_brcm_rpi-common/commit/2abdad7)): Android 10 dropped the old `audio_policy.conf` format, and without that flag the build stopped in `AudioPolicyManager.cpp`.
