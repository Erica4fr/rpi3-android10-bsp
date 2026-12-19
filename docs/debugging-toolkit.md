# Debugging toolkit

The Pi 3 has no USB device mode, so `adb` over USB, the usual way into an Android board, was never available. These are the tools that replaced it, roughly in the order they were added. All of them are off unless enabled in `cmdline.txt` on the boot partition, which any computer can edit.

## HDMI console

`console=tty1` plus the `lineageos_rpi3_debug.config` kernel fragment (VT and fbcon) prints the kernel log on the TV. Recording the boot with a phone and reading the video frame by frame was how the first boot loop was diagnosed. One catch: on the TV used here, the screen went blank when vc4 took over HDMI unless `cmdline.txt` also set `video=HDMI-A-1:1280x720@60`.

## Boot logs on the SD card

`androidboot.debuglog=1` starts a small service that remounts `/boot` read-write and writes `dmesg`, `logcat`, properties, the process list and memory stats to `/boot/logs/bootN`, rotating from 1 to 9 and syncing every second. After a failed boot, the SD card goes into any computer and the logs are plain text on a FAT partition.

[Commit](https://github.com/Erica4fr/android_device_brcm_rpi3/commit/27eb8ad)

## adb over the network, with root

`androidboot.adbnet=1` sets `service.adb.tcp.port=5555` and `persist.sys.usb.config=adb` early in boot, and enables Lineage's `adb root` without going through Settings. Computers still have to be authorized. When the UI was too broken to accept the prompt, building with `RPI_ADB_KEYS=<adbkey.pub>` let the build machine in. The key never enters the tree.

- [Commit: adb over network](https://github.com/Erica4fr/android_device_brcm_rpi3/commit/392126c)
- [Commit: trusted key](https://github.com/Erica4fr/android_device_brcm_rpi3/commit/bd002cf)

With root, most fixes were tested live before any image was built: remount `/vendor` or `/boot`, push the new file, restart the service. A new image was only built to confirm a batch of changes.

## pstore and a hardware watchdog

For panics that froze the board before anything reached the SD card. See [case 3](03-wifi-panics.md) for the parameters and how they caught two brcmfmac panics.

[Commit](https://github.com/Erica4fr/android_device_brcm_rpi3/commit/fc648ac)

## Serial console

A PL2303 USB-TTL adapter on GPIO14 (pin 8) and ground (pin 14), at 115200 8N1. The adapter's TX line measured 4.77 V, so it stays unconnected: the console is read-only, which is all a boot log needs. Pin 6, the usual ground, was taken by the case fan, so the fan moved to pins 4 and 6 and the adapter used pin 14. See [case 4](04-hdmi-hotplug.md) for what it found.

## Workflow notes

- The build machine had no SD card reader. Another computer flashed the images and copied `/boot/logs` back over the network.
- Two mistakes worth avoiding. First, `stop` with no arguments also stops `netd`, which drops adb over the network. Second, cutting off a `dumpsys media.audio_flinger` with `head` kills the audio HAL with SIGPIPE. Save the dump to a file first, then filter it.
