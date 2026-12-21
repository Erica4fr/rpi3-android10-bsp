# Installing the image

This guide is for anyone who has a Raspberry Pi 3 and an old TV and wants Android on it, for example to run a streaming app. You don't need to build anything.

[Guía en español](instalar.md) · [How it compares with KonstaKANG's build](../README.md#compared-with-konstakangs-171-build)

## What you need

- A **Raspberry Pi 3 Model B**. The image also carries the device tree for the 3 B+, but it was only tested on a 3 B v1.2.
- Its power supply (5 V, 2.5 A). Weak supplies cause random freezes.
- A **microSD card of 8 GB or more**. The image is 7 GB and leaves about 5 GB for apps and data; to use the rest of a bigger card, see [Using the whole card](#using-the-whole-card).
- A TV or monitor with **HDMI**.
- A USB **keyboard and mouse**. A wireless combo with its own USB receiver works; the build was tested with a Logitech K400 Plus.
- A network: Ethernet or Wi-Fi.

## 1. Download and check it

From the [Releases page](https://github.com/Erica4fr/rpi3-android10-bsp/releases), download the `.img.xz` file and its `.sha256` file. Check that the download is complete:

- **Windows (PowerShell):** `Get-FileHash .\lineage-17.1-*-UNOFFICIAL-rpi3.img.xz` and compare the hash with the `.sha256` file.
- **Linux or macOS:** `sha256sum -c lineage-17.1-*-UNOFFICIAL-rpi3.img.xz.sha256`

## 2. Write it to the card

Use [Raspberry Pi Imager](https://www.raspberrypi.com/software/): Choose OS → Use custom → the `.img.xz` file (no need to unpack it) → Choose storage → your card → Write. Skip the OS customisation it offers; that is for Raspberry Pi OS. balenaEtcher works too.

Writing erases everything on the card.

## 3. First boot

Put the card in the Pi, connect HDMI, keyboard, mouse and network, then plug in the power.

- You'll see a rainbow square, then text, then the boot animation. **The first boot takes about two minutes.** Later boots take about 70 s.
- A setup assistant asks for language, network and a few options.
- The picture starts at **1280x720**, which every HDMI TV accepts.

### Changing the resolution

Put the card in a computer. A small drive named `boot` appears. Open `resolution.txt` with a text editor and write the resolution you want on a single line, for example `1366x768`. Leave the file empty to use the TV's preferred mode.

1280x720 and 1366x768 were tested. Higher resolutions, such as 1920x1080, weren't, and the GPU has limited memory, so if the picture fails to come up, go back to `1280x720`.

### Using the whole card

The partition for apps and data (`userdata`, the last one) doesn't grow by itself: on a 32 GB card about 25 GB stay unused. I recommend growing it with [GParted](https://gparted.org) on a computer with Linux. From Windows or macOS you can boot a GParted Live or Ubuntu USB stick.

1. Back up anything you care about on the Pi. Resizing doesn't erase data, but a power cut halfway through can.
2. Put the card in the computer and open GParted. At the top right, choose the card (check its size, so you don't pick your own disk).
3. Right-click the last partition, `ext4` with the label `userdata`, and choose **Resize/Move**. Drag its right edge to the end and click **Resize/Move**.
4. Click **Apply** (the green check mark) and wait until it finishes.

Android sees the new size on the next boot. Two notes: this wasn't tested with this image, and after resizing, `/data` can no longer be encrypted, because there is no room left for the encryption footer at the end of the partition. This build doesn't encrypt it, so nothing changes unless you turn encryption on later.

## 4. Using it with a keyboard and mouse

The Pi has no buttons, so the keyboard stands in for them:

| Key | Does |
|---|---|
| F1 | Home |
| F2 | Back |
| F3 | Recent apps |
| F4 | Menu |
| F11 | Volume down |
| F12 | Volume up |
| Right mouse button | Back |

Many wireless keyboards send media keys on the top row unless you hold **Fn**. On the K400 Plus, F1 to F4 work as they are, while F11 and F12 need Fn; without it they are Play/Pause and Next track, which also work.

F5 is not a power key on purpose: switching the screen off and on quickly can freeze the picture (see [Known issues](#known-issues)). If your keyboard has its own Power or Sleep key, it works, but don't press it several times in a row. Without a power key, Android 10 shows no power menu. To turn the Pi off, unplug it when it isn't installing or downloading anything. To shut it down cleanly, run `reboot -p` from the Local terminal with root access (see below).

Apps that only work in portrait open upright in the middle of the screen, with black bars at the sides, instead of turning the picture sideways.

## 5. Installing apps

There is no Google Play Store. Install apps from their `.apk` file:

1. Download the `.apk` with the browser, or copy it to a USB drive and plug it in.
2. Open it from the Files app. Android asks you to allow that app to install other apps; allow it and go back.
3. Tap Install.

[F-Droid](https://f-droid.org) is an app store for free software that installs the same way.

### Streaming apps

- **DRM:** the image includes Widevine, the DRM that paid streaming services use, at its software level (L3). Some services limit L3 devices to standard definition, and some refuse devices without Google certification.
- **Video is decoded by the CPU.** The Pi 3 has a hardware H.264 decoder, but this build doesn't use it yet. Lower resolutions play more smoothly.

## 6. More features

- **Sound:** HDMI by default. Bluetooth speakers and headphones pair from Settings. USB microphones work.
- **USB webcams** work with the Camera app.
- **Wi-Fi hotspot:** with the Pi on Ethernet, Settings → Network & internet → Hotspot & tethering shares the connection over Wi-Fi.
- **Developer options:** Settings → About tablet → tap "Build number" seven times. Then, in Settings → System → Developer options:
  - **Root access** for apps, adb or both. Keep it off when you don't need it.
  - **Local terminal**, a terminal app.
  - **SSH server.** It only accepts keys: put your public key in `/data/ssh/authorized_keys` (as root) and connect as `root`.
  - **Android debugging** and **ADB over network**, to use `adb` from a computer on the same network.
- **init.d:** executable scripts in `/system/etc/init.d`, and `/data/local/userinit.sh` if it exists, run as root early in every boot, before the network and the apps start. Writing either needs root; for `/system`, run `mount -o remount,rw /` first. Their messages go to logcat.
- **GPIO, I2C and SPI:** the drivers are in and the devices exist (`/dev/gpiochip0`, `/dev/i2c-1`, `/dev/spidev0.0`), but only root can use them. `i2cdetect` is included.

## Known issues

- **The picture can freeze** if the screen is switched off and on several times within a second, for example with a keyboard's Power or Sleep key. That's why F5 isn't a power key. If it happens, unplug the power and plug it back in.
- Once, after a restart with the TV in standby, the picture froze in the same way. It hasn't happened again.
- The Camera app crashed once in about 195 photos, right after saving a picture.

## Security

This is an **unofficial** build, made by one person, not by LineageOS or KonstaKANG.

- The patch level Android shows is 2023-02-05, but the image includes the security backports LineageOS merged up to April 2026 and WebView 159. It doesn't update itself: rebuilding it picks up whatever LineageOS has merged since.
- SELinux runs in permissive mode, so it gives less protection than a normal phone.
- It is signed with the public test keys that every unofficial build uses.

Fine for watching videos on a TV; don't use it for banking or anything sensitive.

## Building it yourself

See the [manifest README](https://github.com/Erica4fr/android_local_manifest/tree/lineage-17.1-rpi3#building). It needs a Linux computer (WSL 2 works) with about 100 GB free.

## Project status

The project is paused, as of December 2026. The image does what I needed, so I'm not working on it for now. Everything done so far is documented in this repository, but questions and issues may not get an answer for a while.
