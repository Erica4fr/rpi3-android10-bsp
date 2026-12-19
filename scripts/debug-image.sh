#!/bin/bash
# Turn a finished image into a debug image: add the debug options to
# cmdline.txt, optionally set the display mode, and rename the image.
# Run as root.
#
# Usage: debug-image.sh <image.img> <output.img> [WIDTHxHEIGHT]
#
# The options, all handled by the device tree and the kernel:
#   console=tty1 printk.devkmsg=on log_buf_len=1M
#       kernel log on the HDMI console (needs the debug kernel fragment)
#   androidboot.debuglog=1
#       boot logs in /boot/logs/bootN, plus the hardware watchdog
#   androidboot.adbnet=1
#       adb over the network on port 5555, with adb root
#   panic=10 mem=767M ramoops.*
#       after a panic the board resets itself and the last kernel
#       console is in /sys/fs/pstore

set -eu
IMG=${1:?usage: debug-image.sh <image.img> <output.img> [WIDTHxHEIGHT]}
OUT=${2:?usage: debug-image.sh <image.img> <output.img> [WIDTHxHEIGHT]}
MODE=${3:-}
EXTRA="console=tty1 printk.devkmsg=on log_buf_len=1M panic=10 androidboot.debuglog=1 androidboot.adbnet=1 mem=767M ramoops.mem_address=0x2ff00000 ramoops.mem_size=0x100000 ramoops.console_size=0x80000 ramoops.record_size=0x20000"

MNT=$(mktemp -d)
cleanup() {
    mountpoint -q "$MNT" && umount "$MNT"
    rmdir "$MNT"
    kpartx -d "$IMG" > /dev/null 2>&1 || true
}
trap cleanup EXIT

LOOP=$(kpartx -av "$IMG" | awk 'NR==1 { sub(/p[0-9]$/, "", $3); print $3 }')
sleep 2
mount /dev/mapper/${LOOP}p1 "$MNT"
sed -i 's/\r$//' "$MNT/cmdline.txt"
if ! grep -q androidboot.debuglog "$MNT/cmdline.txt"; then
    sed -i "1s/\$/ $EXTRA/" "$MNT/cmdline.txt"
fi
if [ -n "$MODE" ]; then
    echo "$MODE" > "$MNT/resolution.txt"
fi
echo "cmdline.txt ($(wc -l < "$MNT/cmdline.txt") line): $(cat "$MNT/cmdline.txt")"
echo "resolution.txt: $(cat "$MNT/resolution.txt")"

umount "$MNT"
kpartx -d "$IMG" > /dev/null
mv "$IMG" "$OUT"
chown --reference="$(dirname "$OUT")" "$OUT"
ls -la "$OUT"
