# LineageOS 17.1 (Android 10) for the Raspberry Pi 3

Board support for the Raspberry Pi 3, rebuilt from public sources, with a [ready-to-flash image](https://github.com/Erica4fr/rpi3-android10-bsp/releases/latest).

![Android 10 home screen at 1280x720, the resolution the image starts with](images/home-screen.png)

KonstaKANG's [lineage-rpi](https://github.com/lineage-rpi) project shipped LineageOS 17.1 for the Pi 3 and was discontinued in 2020. Its device tree is public, but part of the board support lived in a private repository. An image built from the public sources reset to the firmware's rainbow screen five seconds into the kernel and never drew anything else.

I took that tree to a working system on a Raspberry Pi 3 Model B v1.2. This repository explains how each problem was found and fixed. The code itself lives in fourteen forks, linked below.

**To install it**, without building anything, follow [docs/install.md](docs/install.md).

[Resumen en español](README.es.md) · [Guía de instalación en español](docs/instalar.md)

## Project status: paused

As of December 2026 I've stopped working on this for a while. I started it to watch a streaming app on an old TV with the Pi 3 I already had, and the image now does that. Everything finished up to here is documented below and in [docs/](docs/). Issues and questions may go unanswered for some time.

## Status

| Area | State |
|---|---|
| Boot | Reaches the home screen in about 70 s |
| Display | HDMI at 1280x720 by default or any mode set in `resolution.txt` (1366x768 tested), navigation bar, screen always on, OpenGL ES 2.0 on the VC4 GPU; video goes to an overlay plane and the HVS scales it, so playback takes no GPU time; the screen stays in landscape when an app asks for portrait |
| Network | Ethernet and Wi-Fi (BCM43430); a Wi-Fi hotspot gives a client about 30 Mbps, with Ethernet as the uplink |
| Bluetooth | BCM43430 through the kernel driver and the btlinux HAL; pairing and A2DP audio tested with a PC |
| Audio and video | HDMI, the 3.5 mm jack or Bluetooth; USB microphones; music and video through the software decoders |
| Camera | USB (UVC) webcams: preview and photos |
| DRM | Widevine L3, for streaming apps |
| Memory | 951 MB for Android (it was 756) and 384 MB of CMA for the GPU |
| Input | USB keyboard and mouse; F1 to F4, F11 and F12 act as Home, Back, Recents, Menu and volume, and the right mouse button goes back |
| Expansion | GPIO, I2C and SPI drivers and device nodes, for root |
| Debugging | In debug images: adb over the network, boot logs on the SD card, serial console, pstore with a hardware watchdog, an image checker |
| Developer options | Root access for apps, adb or both; a local terminal; an SSH server |
| Boot scripts | init.d: executable scripts in `/system/etc/init.d`, and `/data/local/userinit.sh`, run as root at boot, as in LineageOS up to 16.0 |
| Not done yet | IR remote, SELinux in enforcing mode, hardware video decoding |

Known issues:

- Switching the display off and on several times within a second, as a power key pressed repeatedly does, stalls the vc4 display pipeline (`flip_done timed out`) until a reboot. That's why F5 isn't mapped to Power.
- Once, after a warm reboot with the TV in standby, the same stall happened. It hasn't happened again.
- The camera app crashed once in about 195 photos, inside Mesa's vc4 driver, right after saving a picture. It hasn't come back in longer runs.

## Compared with KonstaKANG's 17.1 build

This build starts from KonstaKANG's work, and his last LineageOS 17.1 release for the Pi 3 is the one most people know. His column comes from his [release page](https://konstakang.com/devices/rpi3/LineageOS17.1/); I haven't seen the private part of his code.

| | KonstaKANG's 17.1 (November 2020) | This build (December 2026) |
|---|---|---|
| Download | Discontinued, no longer available | [Releases](https://github.com/Erica4fr/rpi3-android10-bsp/releases) |
| Source | Device tree public, part of it private | All public |
| Kernel / Mesa | 4.19.155 / 20.2.2 | 4.19.275 / 20.3.3 |
| Security | Patch level 2020-11-05 | Shows 2023-02-05, with LineageOS backports up to April 2026 |
| Audio, Bluetooth, Wi-Fi, hotspot | Yes | Yes |
| USB webcams | Yes | Yes |
| Official Pi camera | Yes | Not tested |
| Root, terminal, SSH, init.d | Yes | Yes |
| Function keys, right click as Back, forced landscape | Yes, with F5 as Power | Yes, without F5 as Power |
| GPIO, I2C, SPI | Yes | Yes, for root |
| DAC, IR remotes, RTC, touchscreens | Yes | Kernel drivers included, not tested |
| USB GPS | Yes | No GPS HAL |
| TWRP, Raspberry Pi settings menu, SwiftShader | Yes | No |
| GPIO21 power button, booting from USB | Yes | No |
| Growing `/data` to the card | A zip for TWRP | GParted, by hand |
| Pi 3 B+ | Yes | Not tested |
| Hardware video decoding | No | No |
| SELinux | Permissive | Permissive |

## The problems, in the order they showed up

1. [Rainbow screen and a reboot loop](docs/01-boot-loop.md). First stage init couldn't mount `/boot`. Finding that out first meant fixing a kernel config script that failed without saying so.
2. [No picture, then a GPU out of memory](docs/02-display.md). The composer gave up because HDMI and composite video share a CRTC. Later the GPU ran out of contiguous memory at the TV's native resolution.
3. [Kernel panics when Wi-Fi connects](docs/03-wifi-panics.md). Two NULL pointer dereferences in brcmfmac, caught with pstore and a hardware watchdog because the board froze without a trace.
4. [Switching TV inputs restarted Android](docs/04-hdmi-hotplug.md). Found with a serial console: Android 10 can't survive losing its primary display.
5. [No sound](docs/05-audio.md). No audio HAL, no codec list, and media volume starting at −33 dB.
6. [Video](docs/06-video.md). A YUV format the vc4 gralloc didn't offer, then a graphics mapper the decoder couldn't load until the build moved to the full VNDK.
7. [Bluetooth over a UART with no flow control](docs/07-bluetooth.md). The userspace driver crashed on the first byte the UART lost. The kernel driver now owns the chip, the UART raises its interrupt earlier, and a broken frame no longer takes Bluetooth down for minutes.
8. [SurfaceFlinger crashed when the GPU ran out of contiguous memory](docs/08-cma.md). vc4 takes every GPU buffer from CMA, and a 1920x1920 wallpaper used 14 MB of it; a 16:9 wallpaper and 384 MB of CMA fixed it.
9. [129 MB of RAM the kernel never used](docs/09-ram.md). Without highmem, the 3G/1G split left the kernel 767 of 896 MB. Android now has 951 MB.
10. [USB microphones made the recording app abort](docs/10-usb-microphone.md). The primary audio HAL answered 0 for the input buffer size, and Android 10 turned that into an integer overflow.
11. [USB webcams](docs/11-usb-webcam.md). An external camera provider, camera use in the gralloc, an AOSP backport in the camera app and a port of an AOSP race fix in cameraserver. Later, two crashes that AOSP still has: the camera app with no camera, and the provider when cameraserver dies.
12. [Wi-Fi hotspot: the slowest queue, then a long one](docs/12-wifi-hotspot.md). The ISP's DSCP marks sent downloads to the background Wi-Fi queue. Then the firmware's own queue added latency under load, tamed by shaping just under the link rate.
13. [SSH never accepted a key](docs/13-ssh.md). StrictModes rejected every key under `/data`. LineageOS had turned it off in 2018, in a file Android doesn't install.
14. [Root access for apps was gone](docs/14-root-access.md). The LineageOS 17.0 su, adapted to 17.1, and the option from 16.0.
15. [Video never reached a vc4 overlay plane](docs/15-video-overlays.md). The GPU composed every video until two drm_hwcomposer backports; then the HVS line buffer caused green artifacts. Now the GPU does nothing during playback.
16. [A TV, a keyboard and no buttons](docs/16-tv-input.md). Function keys through a vendor key layout, the right mouse button as Back in the input reader, and portrait apps kept upright on a landscape TV, since Android 10 dropped the option lineage-rpi used.

The Pi 3 has no USB device mode, so plain adb over USB was never an option. The tools built along the way are described in [docs/debugging-toolkit.md](docs/debugging-toolkit.md).

## Code

Each commit message says what was broken, what changed and how it was tested.

| Fork | Branch | Commits |
|---|---|---|
| [android_device_brcm_rpi3](https://github.com/Erica4fr/android_device_brcm_rpi3/commits/lineage-17.1-rpi3) | `lineage-17.1-rpi3` | 22 |
| [android_device_brcm_rpi-common](https://github.com/Erica4fr/android_device_brcm_rpi-common/commits/lineage-17.1-rpi3) | `lineage-17.1-rpi3` | 27 |
| [android_kernel_brcm_rpi](https://github.com/Erica4fr/android_kernel_brcm_rpi/commits/lineage-17.1-4.19-rpi3) | `lineage-17.1-4.19-rpi3` | 15 |
| [android_packages_apps_Settings](https://github.com/Erica4fr/android_packages_apps_Settings/commits/lineage-17.1-rpi3) | `lineage-17.1-rpi3` | 3 |
| [android_external_minigbm](https://github.com/Erica4fr/android_external_minigbm/commits/lineage-17.1-rpi3) | `lineage-17.1-rpi3` | 2 |
| [android_external_drm_hwcomposer](https://github.com/Erica4fr/android_external_drm_hwcomposer/commits/lineage-17.1-rpi3) | `lineage-17.1-rpi3` | 3 (upstream backports) |
| [android_packages_apps_Camera2](https://github.com/Erica4fr/android_packages_apps_Camera2/commits/lineage-17.1-rpi3) | `lineage-17.1-rpi3` | 2 (an upstream backport and a fix) |
| [android_frameworks_av](https://github.com/Erica4fr/android_frameworks_av/commits/lineage-17.1-rpi3) | `lineage-17.1-rpi3` | 1 (an upstream fix, ported) |
| [android_system_extras_su](https://github.com/Erica4fr/android_system_extras_su/commits/lineage-17.1-rpi3) | `lineage-17.1-rpi3` | 4 (the LineageOS 17.0 su, adapted) |
| [android_external_openssh](https://github.com/Erica4fr/android_external_openssh/commits/lineage-17.1-rpi3) | `lineage-17.1-rpi3` | 1 |
| [android_hardware_interfaces](https://github.com/Erica4fr/android_hardware_interfaces/commits/lineage-17.1-rpi3) | `lineage-17.1-rpi3` | 1 |
| [android_frameworks_native](https://github.com/Erica4fr/android_frameworks_native/commits/lineage-17.1-rpi3) | `lineage-17.1-rpi3` | 1 |
| [proprietary_vendor_brcm](https://github.com/Erica4fr/proprietary_vendor_brcm/commits/lineage-17.1-rpi3) | `lineage-17.1-rpi3` | 2 (unused blobs out, firmware licences in) |
| [android_local_manifest](https://github.com/Erica4fr/android_local_manifest/commits/lineage-17.1-rpi3) | `lineage-17.1-rpi3` | 11 |

To build it, follow the [manifest README](https://github.com/Erica4fr/android_local_manifest/tree/lineage-17.1-rpi3#building).

## Setup

- Raspberry Pi 3 Model B v1.2 with the official 2.5 A power supply, connected over HDMI to a 1366x768 TV.
- Builds on Ubuntu 22.04 under WSL 2. The source tree plus `out/` takes about 100 GB.
- A PL2303 USB-TTL adapter for the serial console. Its TX line is 5 V, so it is wired for receiving only.
- Tested with a Logitech K400 Plus wireless keyboard, a FIFINE USB microphone, a Logitech C525 webcam and a Windows PC as the Bluetooth audio sink.

## Credits

The starting point is [lineage-rpi](https://github.com/lineage-rpi) by KonstaKANG and [LineageOS](https://github.com/LineageOS); their commits keep their authorship in the forks. So do the upstream fixes I backported, by Roman Stratiienko (drm_hwcomposer), Dom Cobley (vc4), Patrick Pun (Camera2) and Shuzhen Wang (cameraserver). alsa-lib's `iec958` plugin documents the HDMI audio format that the vc4 driver expects, and Rockchip's TV box trees showed where to turn the right mouse button into Back.

## License

The documentation and scripts in this repository are under the [MIT license](LICENSE). The forks keep their own licenses: GPL-2.0 for the kernel and Apache 2.0 for the Android trees.

The image also carries proprietary firmware and libraries, which none of those licenses cover: the Raspberry Pi boot firmware (`LICENCE.broadcom`), the Wi-Fi and Bluetooth firmware (`LICENCE.broadcom_bcm43xx` and `LICENCE.cypress`, all three on the boot partition) and Widevine, the DRM that streaming apps need, which no license allows redistributing.
