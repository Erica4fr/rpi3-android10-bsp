#!/bin/bash
# Build the SD card image with the tree's mkimg.sh, move it to the images
# directory and show what ended up in the boot partition.
# Run as root: mkimg.sh needs loop devices and mounts.
#
# Usage: make-image.sh <source tree> [images dir]
#   images dir defaults to <tree>/../images

set -eu
TOP=$(realpath "${1:?usage: make-image.sh <source tree> [images dir]}")
DEST=${2:-$(dirname "$TOP")/images}
OWNER=$(stat -c %U "$TOP")

cd "$TOP/device/brcm/rpi3"
bash mkimg.sh   # called through bash: its first line is "#/bin/bash", without the "!"
IMG=$(ls -t lineage-17.1-*-rpi3.img | head -1)
mkdir -p "$DEST"
mv "$IMG" "$DEST/"
chown -R "$OWNER": "$DEST"
cd "$DEST"

MNT=$(mktemp -d)
cleanup() {
    mountpoint -q "$MNT" && umount "$MNT"
    rmdir "$MNT"
    kpartx -d "$IMG" > /dev/null 2>&1 || true
}
trap cleanup EXIT

echo "=== partitions of $IMG"
fdisk -l "$IMG" | grep -E "^Disk $IMG|^$IMG"
LOOP=$(kpartx -av "$IMG" | awk 'NR==1 { sub(/p[0-9]$/, "", $3); print $3 }')
sleep 2
echo "=== labels"
for p in 1 2 3 4; do
    printf "p%s: %s\n" $p "$(blkid -o value -s LABEL /dev/mapper/${LOOP}p$p)"
done
echo "=== boot partition"
mount -o ro /dev/mapper/${LOOP}p1 "$MNT"
ls "$MNT" | tr '\n' ' '; echo
echo "overlays: $(ls "$MNT/overlays" | wc -l)"
ls -la "$DEST/$IMG"
