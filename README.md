# Android 10 on the Raspberry Pi 3

Board support for LineageOS 17.1 (Android 10) on the Raspberry Pi 3, rebuilt from public sources.

![Android 10 home screen on a 1366x768 TV](images/home-screen.png)

KonstaKANG's [lineage-rpi](https://github.com/lineage-rpi) project shipped LineageOS 17.1 for the Pi 3 and was discontinued in 2020. Its device tree is public, but part of the board support lived in a private repository. An image built from the public sources reset to the firmware's rainbow screen five seconds into the kernel and never drew anything else.

I took that tree to a working system on a Raspberry Pi 3 Model B v1.2. This repository explains how each problem was found and fixed. The code itself lives in eleven forks, linked below.

[Resumen en español](README.es.md)

## Status

| Area | State |
|---|---|
| Boot | Reaches the home screen in about 70 s |
| Display | HDMI at the TV's native 1366x768, navigation bar, screen always on, OpenGL ES 2.0 on the VC4 GPU; video goes to an overlay plane and the HVS scales it, so playback takes no GPU time |
| Network | Ethernet and Wi-Fi (BCM43430); a Wi-Fi hotspot gives a client about 30 Mbps, with Ethernet as the uplink |
| Bluetooth | BCM43430 through the kernel driver and the btlinux HAL; pairing and A2DP audio tested with a PC |
| Audio and video | HDMI, the 3.5 mm jack or Bluetooth; USB microphones; music and video through the software decoders |
| Camera | USB (UVC) webcams: preview and photos |
| Memory | 951 MB for Android (it was 756) and 384 MB of CMA for the GPU |
| Input | USB mouse |
| Debugging | adb over the network, boot logs on the SD card, serial console, pstore with a hardware watchdog, an image checker |
| Developer options | Root access for apps, adb or both; a local terminal; an SSH server |
| Not done yet | IR remote, SELinux in enforcing mode, hardware video decoding |

Known issues:

- Once, after a warm reboot with the TV in standby, the vc4 display pipeline stalled (`flip_done timed out`). It hasn't happened again.
- The camera app crashed once in about 195 photos, inside Mesa's vc4 driver, right after saving a picture. It hasn't come back in longer runs.

## The problems, in the order they showed up

1. [Rainbow screen and a reboot loop](docs/01-boot-loop.md). First stage init couldn't mount `/boot`. Finding that out first meant fixing a kernel config script that failed without saying so.
2. [No picture, then a GPU out of memory](docs/02-display.md). The composer gave up because HDMI and composite video share a CRTC. Later the GPU ran out of contiguous memory at the TV's native resolution.
3. [Kernel panics when Wi-Fi connects](docs/03-wifi-panics.md). Two NULL pointer dereferences in brcmfmac, caught with pstore and a hardware watchdog because the board froze without a trace.
4. [Switching TV inputs restarted Android](docs/04-hdmi-hotplug.md). Found with a serial console: Android 10 can't survive losing its primary display.
5. [No sound](docs/05-audio.md). No audio HAL, no codec list, and media volume starting at −33 dB.
6. [Video](docs/06-video.md). A YUV format the vc4 gralloc didn't offer, then a graphics mapper the decoder couldn't load until the build moved to the full VNDK.

The write-ups for the next ones are still to come; until then, the commit messages tell each story.

7. Bluetooth. The userspace driver crashed on the first byte the UART lost, and this board has no flow control to the chip. The kernel driver now owns the chip ([kernel](https://github.com/Erica4fr/android_kernel_brcm_rpi/commit/68a4bd2f2), [rpi3](https://github.com/Erica4fr/android_device_brcm_rpi3/commit/1a7a607)), the RX FIFO raises its interrupt earlier, and a broken frame no longer takes Bluetooth down for minutes ([FIFO](https://github.com/Erica4fr/android_kernel_brcm_rpi/commit/931efc6c3), [stale frames](https://github.com/Erica4fr/android_kernel_brcm_rpi/commit/c38c416a7)).
8. [SurfaceFlinger crashed when the GPU ran out of CMA](https://github.com/Erica4fr/android_device_brcm_rpi3/commit/f9b0732). vc4 takes every GPU buffer from contiguous memory, and a 1920x1920 wallpaper used 14 MB of it; a 16:9 wallpaper and [384 MB of CMA](https://github.com/Erica4fr/android_device_brcm_rpi3/commit/7dc479b) fixed it.
9. [129 MB of RAM went unused](https://github.com/Erica4fr/android_kernel_brcm_rpi/commit/f79c4eb05). Without highmem, the 3G/1G memory split left the kernel 767 of 896 MB. The ramoops region [moved to the device tree](https://github.com/Erica4fr/android_kernel_brcm_rpi/commit/f94b19991) and the GPU firmware [got 64 MB](https://github.com/Erica4fr/android_device_brcm_rpi3/commit/48d83f9) instead of 128.
10. [USB microphones made the recording app abort](https://github.com/Erica4fr/android_device_brcm_rpi-common/commit/65dbb8e). The primary audio HAL answered 0 for the input buffer size, and Android 10 turned that into an integer overflow.
11. USB webcams. The external camera provider ([rpi-common](https://github.com/Erica4fr/android_device_brcm_rpi-common/commit/589d25c)), camera use in the gralloc ([minigbm](https://github.com/Erica4fr/android_external_minigbm/commit/38478fa)), an AOSP backport so the camera app accepts external cameras ([Camera2](https://github.com/Erica4fr/android_packages_apps_Camera2/commit/3f2275f)), and a port of an AOSP race fix in cameraserver that lost the webcam on some boots ([frameworks/av](https://github.com/Erica4fr/android_frameworks_av/commit/6bf4a7b)).
12. [Hotspot downloads used the slowest Wi-Fi queue](https://github.com/Erica4fr/android_device_brcm_rpi-common/commit/695de07). The [hotspot](https://github.com/Erica4fr/android_device_brcm_rpi-common/commit/a1a2b84) worked, but clients downloaded at 11-14 Mbps over a link that carries 28.6. The ISP marks every download AF41; when forwarding, the kernel reads that as the old TOS hint for bulk traffic, and brcmfmac sends bulk traffic to the background queue. A netd hook now sends forwarded traffic best effort, and clients get about 30 Mbps.
13. [SSH never accepted a key](https://github.com/Erica4fr/android_external_openssh/commit/b56e39c). LineageOS ships sshd but no service for it, and its config left StrictModes on: /data belongs to system, so sshd refused every key. Lineage had turned StrictModes off in 2018, in a file Android doesn't install. Now sshd follows a [switch in Developer options](https://github.com/Erica4fr/android_packages_apps_Settings/commit/657e1d2) through a [service in the device tree](https://github.com/Erica4fr/android_device_brcm_rpi-common/commit/f68bba0).
14. [Root access for apps was gone](https://github.com/Erica4fr/android_packages_apps_Settings/commit/bdfa93e). LineageOS 17.1 dropped its su along with the option in Developer options. The LineageOS 17.0 su is back, [without AppOps, which Android 10 lacks, and as /system/bin/su next to the AOSP one](https://github.com/Erica4fr/android_system_extras_su/commits/lineage-17.1-rpi3), and so is the option from LineageOS 16.0. With root access off, the kernel hides su from apps.
15. [Video never reached a vc4 overlay plane](https://github.com/Erica4fr/android_device_brcm_rpi3/commit/2c247c3). An early display stall had been blamed on video in an overlay plane, so overlays were off. In fact `scale_with_gpu`, on since the first commit, sent every scaled layer to the GPU, and drm_hwcomposer could not import the three-plane YV12 buffers from minigbm until two backports ([1](https://github.com/Erica4fr/android_external_drm_hwcomposer/commit/24b5078), [2](https://github.com/Erica4fr/android_external_drm_hwcomposer/commit/3a8642c)). Then the TV showed green artifacts as a video closed: the 4.19 kernel handed out the HVS line buffer in pixels while the hardware counts pairs of pixels, so a second scaled plane landed in the wrong place ([LBM fix](https://github.com/Erica4fr/android_kernel_brcm_rpi/commit/ee8ca2868), plus a [PixelValve FIFO fix](https://github.com/Erica4fr/android_kernel_brcm_rpi/commit/40db3b50a) as a precaution). Now the HVS scales the video and the GPU, which took about 304 interrupts per second during playback, does nothing.

The Pi 3 has no USB device mode, so plain adb over USB was never an option. The tools built along the way are described in [docs/debugging-toolkit.md](docs/debugging-toolkit.md).

## Code

Each commit message says what was broken, what changed and how it was tested.

| Fork | Branch | Commits |
|---|---|---|
| [android_device_brcm_rpi3](https://github.com/Erica4fr/android_device_brcm_rpi3/commits/lineage-17.1-rpi3) | `lineage-17.1-rpi3` | 21 |
| [android_device_brcm_rpi-common](https://github.com/Erica4fr/android_device_brcm_rpi-common/commits/lineage-17.1-rpi3) | `lineage-17.1-rpi3` | 21 |
| [android_kernel_brcm_rpi](https://github.com/Erica4fr/android_kernel_brcm_rpi/commits/lineage-17.1-4.19-rpi3) | `lineage-17.1-4.19-rpi3` | 14 |
| [android_packages_apps_Settings](https://github.com/Erica4fr/android_packages_apps_Settings/commits/lineage-17.1-rpi3) | `lineage-17.1-rpi3` | 3 |
| [android_external_minigbm](https://github.com/Erica4fr/android_external_minigbm/commits/lineage-17.1-rpi3) | `lineage-17.1-rpi3` | 2 |
| [android_external_drm_hwcomposer](https://github.com/Erica4fr/android_external_drm_hwcomposer/commits/lineage-17.1-rpi3) | `lineage-17.1-rpi3` | 3 (upstream backports) |
| [android_packages_apps_Camera2](https://github.com/Erica4fr/android_packages_apps_Camera2/commits/lineage-17.1-rpi3) | `lineage-17.1-rpi3` | 1 (an upstream backport) |
| [android_frameworks_av](https://github.com/Erica4fr/android_frameworks_av/commits/lineage-17.1-rpi3) | `lineage-17.1-rpi3` | 1 (an upstream fix, ported) |
| [android_system_extras_su](https://github.com/Erica4fr/android_system_extras_su/commits/lineage-17.1-rpi3) | `lineage-17.1-rpi3` | 4 (the LineageOS 17.0 su, adapted) |
| [android_external_openssh](https://github.com/Erica4fr/android_external_openssh/commits/lineage-17.1-rpi3) | `lineage-17.1-rpi3` | 1 |
| [android_local_manifest](https://github.com/Erica4fr/android_local_manifest/commits/lineage-17.1-rpi3) | `lineage-17.1-rpi3` | 7 |

To build it, follow the [manifest README](https://github.com/Erica4fr/android_local_manifest/tree/lineage-17.1-rpi3#building).

## Setup

- Raspberry Pi 3 Model B v1.2 with the official 2.5 A power supply, connected over HDMI to a 1366x768 TV.
- Builds on Ubuntu 22.04 under WSL 2. The source tree plus `out/` takes about 100 GB.
- A PL2303 USB-TTL adapter for the serial console. Its TX line is 5 V, so it is wired for receiving only.
- Tested with a FIFINE USB microphone, a Logitech C525 webcam and a Windows PC as the Bluetooth audio sink.

## Credits

The starting point is [lineage-rpi](https://github.com/lineage-rpi) by KonstaKANG and [LineageOS](https://github.com/LineageOS); their commits keep their authorship in the forks. So do the upstream fixes I backported, by Roman Stratiienko (drm_hwcomposer), Dom Cobley (vc4), Patrick Pun (Camera2) and Shuzhen Wang (cameraserver). alsa-lib's `iec958` plugin documents the HDMI audio format that the vc4 driver expects.

## License

The documentation and scripts in this repository are under the [MIT license](LICENSE). The forks keep their own licenses: GPL-2.0 for the kernel and Apache 2.0 for the Android trees.
