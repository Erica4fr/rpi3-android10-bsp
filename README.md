# Android 10 on the Raspberry Pi 3

Board support for LineageOS 17.1 (Android 10) on the Raspberry Pi 3, rebuilt from public sources.

![Android 10 home screen on a 1366x768 TV](images/home-screen.png)

KonstaKANG's [lineage-rpi](https://github.com/lineage-rpi) project shipped LineageOS 17.1 for the Pi 3 and was discontinued in 2020. Its device tree is public, but part of the board support lived in a private repository. An image built from the public sources reset to the firmware's rainbow screen five seconds into the kernel and never drew anything else.

I took that tree to a working system on a Raspberry Pi 3 Model B v1.2. This repository explains how each problem was found and fixed. The code itself lives in seven forks, linked below.

[Resumen en español](README.es.md)

## Status

| Area | State |
|---|---|
| Boot | Reaches the home screen in about 70 s |
| Display | HDMI at the TV's native 1366x768, navigation bar, screen always on |
| Network | Ethernet and Wi-Fi (BCM43430) |
| Audio and video | HDMI or the 3.5 mm jack; music and video through the software decoders |
| Input | USB mouse |
| Debugging | adb over the network, boot logs on the SD card, serial console, pstore with a hardware watchdog |
| Not done yet | Bluetooth, SELinux in enforcing mode, hardware video decoding |

Known issue: after some warm reboots the vc4 display pipeline stalls (`flip_done timed out`) and SurfaceFlinger composes black until the composer is restarted. The cause is still open.

## The problems, in the order they showed up

1. [Rainbow screen and a reboot loop](docs/01-boot-loop.md). First stage init couldn't mount `/boot`. Finding that out first meant fixing a kernel config script that failed without saying so.
2. [No picture, then a GPU out of memory](docs/02-display.md). The composer gave up because HDMI and composite video share a CRTC. Later the GPU ran out of contiguous memory at the TV's native resolution.
3. [Kernel panics when Wi-Fi connects](docs/03-wifi-panics.md). Two NULL pointer dereferences in brcmfmac, caught with pstore and a hardware watchdog because the board froze without a trace.
4. [Switching TV inputs restarted Android](docs/04-hdmi-hotplug.md). Found with a serial console: Android 10 can't survive losing its primary display.
5. [No sound](docs/05-audio.md). No audio HAL, no codec list, and media volume starting at −33 dB.
6. [Video](docs/06-video.md). A YUV format the vc4 gralloc didn't offer, then a graphics mapper the decoder couldn't load until the build moved to the full VNDK.

The Pi 3 has no USB device mode, so plain adb over USB was never an option. The tools built along the way are described in [docs/debugging-toolkit.md](docs/debugging-toolkit.md).

## Code

Each commit message says what was broken, what changed and how it was tested.

| Fork | Branch | Commits |
|---|---|---|
| [android_device_brcm_rpi3](https://github.com/Erica4fr/android_device_brcm_rpi3/commits/lineage-17.1-rpi3) | `lineage-17.1-rpi3` | 11 |
| [android_device_brcm_rpi-common](https://github.com/Erica4fr/android_device_brcm_rpi-common/commits/lineage-17.1-rpi3) | `lineage-17.1-rpi3` | 12 |
| [android_kernel_brcm_rpi](https://github.com/Erica4fr/android_kernel_brcm_rpi/commits/lineage-17.1-4.19-rpi3) | `lineage-17.1-4.19-rpi3` | 5 |
| [android_packages_apps_Settings](https://github.com/Erica4fr/android_packages_apps_Settings/commits/lineage-17.1-rpi3) | `lineage-17.1-rpi3` | 1 |
| [android_external_minigbm](https://github.com/Erica4fr/android_external_minigbm/commits/lineage-17.1-rpi3) | `lineage-17.1-rpi3` | 1 |
| [android_external_drm_hwcomposer](https://github.com/Erica4fr/android_external_drm_hwcomposer/commits/lineage-17.1-rpi3) | `lineage-17.1-rpi3` | 1 (an upstream backport) |
| [android_local_manifest](https://github.com/Erica4fr/android_local_manifest/commits/lineage-17.1-rpi3) | `lineage-17.1-rpi3` | 4 |

To build it, follow the [manifest README](https://github.com/Erica4fr/android_local_manifest/tree/lineage-17.1-rpi3#building).

## Setup

- Raspberry Pi 3 Model B v1.2 with the official 2.5 A power supply, connected over HDMI to a 1366x768 TV.
- Builds on Ubuntu 22.04 under WSL 2. The source tree plus `out/` takes about 100 GB.
- A PL2303 USB-TTL adapter for the serial console. Its TX line is 5 V, so it is wired for receiving only.

## Credits

The starting point is [lineage-rpi](https://github.com/lineage-rpi) by KonstaKANG and [LineageOS](https://github.com/LineageOS); their commits keep their authorship in the forks. alsa-lib's `iec958` plugin documents the HDMI audio format that the vc4 driver expects.

## License

The documentation and scripts in this repository are under the [MIT license](LICENSE). The forks keep their own licenses: GPL-2.0 for the kernel and Apache 2.0 for the Android trees.
