#!/bin/bash
# Compress an image for flashing, test the archive, write its SHA-256 and,
# optionally, copy both files somewhere else and verify the copy.
#
# Usage: compress.sh <image.img> [destination dir]

set -eu
IMG=${1:?usage: compress.sh <image.img> [destination dir]}
DEST=${2:-}

cd "$(dirname "$IMG")"
NAME=$(basename "$IMG")
rm -f "$NAME.xz"
xz -T0 -3 -k "$NAME"
xz -t "$NAME.xz"
sha256sum "$NAME.xz" > "$NAME.xz.sha256"

if [ -n "$DEST" ]; then
    mkdir -p "$DEST"
    cp "$NAME.xz" "$NAME.xz.sha256" "$DEST/"
    cd "$DEST"
fi
sha256sum -c "$NAME.xz.sha256"
ls -la "$NAME.xz"
