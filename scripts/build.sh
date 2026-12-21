#!/bin/bash
# Build LineageOS 17.1 for the Raspberry Pi 3 and keep the full log.
#
# Usage: build.sh <log name> [targets...]
#   The default targets are the ones mkimg.sh needs.
#   The log goes next to the source tree: <tree>/../<log name>.log
#
# Environment:
#   LINEAGE_TOP   source tree (default: ~/android/lineage)
#   RPI_ADB_KEYS  adb public key trusted by debug builds
#                 (default: ~/.android/adbkey.pub, if it exists;
#                 "none" for an image you share, so no computer is trusted)

TOP=${LINEAGE_TOP:-$HOME/android/lineage}
LOG="$(dirname "$TOP")/${1:-build}.log"
shift
TARGETS="${*:-kernel ramdisk systemimage vendorimage}"
cd "$TOP" || exit 1

export LC_ALL=C               # Android 10's prebuilt flex and bison fail with the Ubuntu 22.04 locale
export PATH="$HOME/bin:$PATH" # repo
if [ "${RPI_ADB_KEYS:-}" = none ]; then
    unset RPI_ADB_KEYS
elif [ -z "${RPI_ADB_KEYS:-}" ] && [ -f "$HOME/.android/adbkey.pub" ]; then
    export RPI_ADB_KEYS="$HOME/.android/adbkey.pub"
fi

(
    echo "start: $(date) | targets: $TARGETS"
    source build/envsetup.sh
    lunch lineage_rpi3-userdebug > /dev/null
    m -j"$(nproc)" $TARGETS
    status=$?
    echo "end: $(date) | exit $status"
    exit $status
) > "$LOG" 2>&1
status=$?

echo "build ($TARGETS) exit $status, log in $LOG"
grep -E "^(start|end):|#### " "$LOG" | tail -4
if [ $status -ne 0 ]; then
    echo "--- errors:"
    grep -nE "FAILED:|error:|Error " "$LOG" | head -15
fi
exit $status
