# 7. Bluetooth over a UART with no flow control

## Symptom

The public tree had no Bluetooth at all. The first attempt followed the recipe in the `lineage-15.1` branch: `libbt-vendor` driving `/dev/ttyAMA0` from the Bluetooth HAL. It turned on, but as soon as it started scanning, the HAL aborted and took the Bluetooth app with it:

```
OnDataReady: Unimplemented packet type 1
```

`/proc/tty/driver/ttyAMA` showed `oe:8`: eight overruns of the UART's receive FIFO.

## What I searched first

- raspberrypi/firmware issue #1150, where Phil Elwell explains that the Pi 3 B has no CTS/RTS lines to the Bluetooth chip. The PL011 fix from that thread (`9bf5cd2dc5bf`) was already in the 4.19 tree.
- The mainline device tree for the Pi 3 B (`bcm2837-rpi-3-b.dts`), which describes the chip as a `brcm,bcm43438-bt` node on the UART.
- raspberry-vanilla's `bcm2708-rpi-bt.dtsi`, and how Raspberry Pi OS brings the chip up (`btuart` at 921600, no flow control, `quiet` on the command line).
- Upstream `hci_bcm` commits about RTS at power-on and about reading the address from `local-bd-address`.

## Layer 1: let the kernel own the chip

Without flow control, bytes will be lost now and then. The HAL's H4 parser aborts on the first byte out of place, so the parser had to move somewhere that can survive one: the kernel's `hci_bcm` driver over serdev. Android then talks to the kernel's HCI user channel through the `btlinux` HAL.

That took a device tree node at 921600 baud ([commit](https://github.com/Erica4fr/android_kernel_brcm_rpi/commit/68a4bd2f2)), `CONFIG_SERIAL_DEV_CTRL_TTYPORT` so that serdev claims the port, and the chip's patch file built into the kernel, because `hci_bcm` asks for it before `/vendor` is mounted ([commit](https://github.com/Erica4fr/android_kernel_brcm_rpi/commit/faa1bd132)). On the Android side: the `btlinux` HAL, `ueventd` rules for the new `rfkill` path ([commit](https://github.com/Erica4fr/android_device_brcm_rpi3/commit/1a7a607)), and the A2DP audio module ([commit](https://github.com/Erica4fr/android_device_brcm_rpi-common/commit/571d9b3)).

I tried backporting the patches that read the Bluetooth address from the device tree, then took them out: the firmware leaves that property empty, and an all-zero address left the controller stuck in setup. They weren't needed anyway, since the chip already reports `B8:27:EB:XX:XX:XX` (last three bytes hidden), the same address Raspberry Pi OS derives from the serial number.

## Layer 2: the console overran the UART

With the console at log level 7, `hci0` failed with timeouts right after loading its patch, and the overrun count went up. In 4.19, console messages are written with interrupts off. One line on `ttyS0` at 115200 baud takes about 9 ms, and at 921600 the receive FIFO fills in under 0.2 ms. With `kernel.printk=1` the same initialization went through cleanly, so the image now boots with `quiet`, as Raspberry Pi OS does ([commit](https://github.com/Erica4fr/android_device_brcm_rpi3/commit/855674a)).

## Layer 3: one lost byte stopped Bluetooth for minutes

Under load, bytes were still being lost. One of them misaligned the kernel's H4 reader: a half-built frame waited for about 255 bytes that never came and swallowed everything after it, including the `HCI_Reset` from each restart of the Android stack. The stack restarted five times ("Bluetooth keeps stopping") until the kernel gave up on the frame:

```
[  457.308928] Bluetooth: hci0: Frame reassembly failed (-84)
```

The `irqsoff` tracer and IRQ events on CPU0, the only core that handles peripherals on the BCM2837, showed why bytes were lost. In 30 s of scanning, USB interrupts ran past 87 µs 766 times, the timer 373 times, the GPU 155 times and the SD card 18 times. With the FIFO raising its interrupt at half full, 87 µs is all the margin there is at 921600 baud.

Two changes:

- A new `rx-fifo-low-threshold` property for the PL011, set only on the Pi 3 B's Bluetooth UART, raises the receive interrupt at 1/8 of the FIFO. The margin grows to 152 µs ([driver](https://github.com/Erica4fr/android_kernel_brcm_rpi/commit/931efc6c3), [device tree](https://github.com/Erica4fr/android_kernel_brcm_rpi/commit/b7b5cdd58)).
- `hci_bcm` drops a frame that is still incomplete 500 ms after its last byte. The chip sends each frame in one go, within milliseconds ([commit](https://github.com/Erica4fr/android_kernel_brcm_rpi/commit/c38c416a7)).

## Result

Six 60 s scans with network traffic running at the same time: about 7 overruns with the old kernel, 7 with only the frame timeout (three stale frames dropped, no stack restarts), and 1 with both changes. A PC paired in 5 s, and A2DP audio to it played a 1:17 MP3 cleanly, with no new overruns.

A stray overrun can still happen, since some interrupt handlers run longer than 152 µs. The real fix would be DMA for the PL011's receive side, which isn't enabled on the Pi; I found no one who has tried it.
