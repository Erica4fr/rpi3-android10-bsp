#!/bin/bash
# Look inside a finished image and check that each fix made it in.
# Prints "ok" or "FAIL" per check and exits with 1 if anything failed.
# Run as root.
#
# Usage: check-image.sh <image.img> <source tree>

set -u
IMG=${1:?usage: check-image.sh <image.img> <source tree>}
TOP=${2:?usage: check-image.sh <image.img> <source tree>}
PRODUCT=$TOP/out/target/product/rpi3
AAPT2=$TOP/out/host/linux-x86/bin/aapt2
fails=0

check() {  # check <description> <command...>
    if "${@:2}" > /dev/null 2>&1; then
        echo "ok    $1"
    else
        echo "FAIL  $1"
        fails=$((fails + 1))
    fi
}
lacks() {  # lacks <pattern> <file>: the file exists and doesn't contain the pattern
    [ -f "$2" ] && ! grep -q "$1" "$2"
}
resource() {  # resource <apk> <name> <value>
    "$AAPT2" dump resources "$1" | grep -A1 -E "/$2( |$)" | tail -1 | grep -q "$3"
}
array_has() {  # array_has <apk> <string array resource> <item>
    "$AAPT2" dump resources "$1" | grep -A2 -E "array/$2( |$)" | grep -q "\"$3\""
}
png_height() {  # png_height <apk> <png inside the apk> <height in pixels>
    [ "$(unzip -p "$1" "$2" | head -c 24 | tail -c 4 | od -An -tu4 --endian=big | tr -d ' ')" = "$3" ]
}

B=$(mktemp -d) S=$(mktemp -d) V=$(mktemp -d)
cleanup() {
    for m in "$B" "$S" "$V"; do
        mountpoint -q "$m" && umount "$m"
        rmdir "$m"
    done
    kpartx -d "$IMG" > /dev/null 2>&1 || true
}
trap cleanup EXIT

LOOP=$(kpartx -av "$IMG" | awk 'NR==1 { sub(/p[0-9]$/, "", $3); print $3 }')
sleep 2
mount -o ro /dev/mapper/${LOOP}p1 "$B"
mount -o ro /dev/mapper/${LOOP}p2 "$S"
mount -o ro /dev/mapper/${LOOP}p3 "$V"

echo "cmdline.txt: $(cat "$B/cmdline.txt")"
echo "resolution.txt: $(cat "$B/resolution.txt" 2>/dev/null)"
if [ -f "$S/adb_keys" ]; then
    echo "adb_keys: a computer's adb key is built in; do not share this image"
else
    echo "adb_keys: none built in"
fi

echo "--- boot partition and kernel"
check "cmdline.txt is a single line" test "$(wc -l < "$B/cmdline.txt")" -le 1
check "HDMI forced connected (video=...D)" grep -q "video=HDMI-A-1:[^ ]*D" "$B/cmdline.txt"
check "zImage is the tree's last kernel build" cmp -s "$B/zImage" "$PRODUCT/obj/KERNEL_OBJ/arch/arm/boot/zImage"
check "kernel has the HDMI console (fbcon)" grep -q "^CONFIG_FRAMEBUFFER_CONSOLE=y" "$PRODUCT/obj/KERNEL_OBJ/.config"
check "composite output disabled in config.txt" grep -q "vc4-kms-v3d,.*nocomposite" "$B/config.txt"
check "vc4-kms-v3d overlay knows nocomposite" grep -qa nocomposite "$B/overlays/vc4-kms-v3d.dtbo"
check "Bluetooth node in the device tree" grep -qa "brcm,bcm43438-bt" "$B/bcm2710-rpi-3-b.dtb"
check "kernel drives the Bluetooth UART (serdev)" grep -q "^CONFIG_SERIAL_DEV_CTRL_TTYPORT=y" "$PRODUCT/obj/KERNEL_OBJ/.config"
check "Bluetooth patch built into the kernel" grep -q "^CONFIG_EXTRA_FIRMWARE=.*brcm/BCM43430A1.hcd" "$PRODUCT/obj/KERNEL_OBJ/.config"
# The Bluetooth UART has no flow control on this board: a console line
# printed with interrupts off is enough to overrun its FIFO.
check "quiet kernel console" grep -qw quiet "$B/cmdline.txt"
check "Bluetooth UART raises its RX interrupt early" grep -qa "rx-fifo-low-threshold" "$B/bcm2710-rpi-3-b.dtb"
check "hci_bcm drops stale partial frames" grep -qa "dropping stale partial frame" "$PRODUCT/obj/KERNEL_OBJ/vmlinux"
# vc4 takes every GPU buffer from CMA; 320 MB ran out on the first boot
check "384 MB of CMA for the GPU" grep -q "cma=384M" "$B/cmdline.txt"
# Without highmem, the 3G/1G split left 129 MB of the 896 MB unused
check "kernel maps all RAM as low memory (VMSPLIT_3G_OPT)" grep -q "^CONFIG_VMSPLIT_3G_OPT=y" "$PRODUCT/obj/KERNEL_OBJ/.config"
check "kernel has fq_codel" grep -q "^CONFIG_NET_SCH_FQ_CODEL=y" "$PRODUCT/obj/KERNEL_OBJ/.config"
check "ramoops region in the device tree" grep -qa "ramoops@2ff00000" "$B/bcm2710-rpi-3-b.dtb"
check "no RAM limit in cmdline.txt" lacks " mem=" "$B/cmdline.txt"
check "64 MB for the GPU firmware" grep -q "^gpu_mem=64$" "$B/config.txt"
check "Wi-Fi and Bluetooth firmware licences on the boot partition" test -f "$B/LICENCE.broadcom_bcm43xx" -a -f "$B/LICENCE.cypress"

echo "--- system"
check "/boot mount point" test -d "$S/boot"
check "navigation bar on" resource "$S/system/framework/framework-res.apk" config_showNavigationBar true
check "screen never turns off" resource "$S/system/priv-app/SettingsProvider/SettingsProvider.apk" def_screen_off_timeout 2147483647
check "lock screen disabled" resource "$S/system/priv-app/SettingsProvider/SettingsProvider.apk" def_lockscreen_disabled true
check "media volume defaults to 15" grep -q "^ro.config.media_vol_default=15" "$S/system/build.prop"
check "no modem (ro.radio.noril)" grep -q "^ro.radio.noril=1$" "$S/system/build.prop"
check "layers on vc4 overlay planes" grep -q "^vendor.hwc.drm.use_overlay_planes=1$" "$S/system/build.prop"
check "the HVS scales layers, not the GPU" grep -q "^vendor.hwc.drm.scale_with_gpu=0$" "$S/system/build.prop"
# Full VNDK: same-process HALs loaded by media.swcodec find the mapper here
check "full VNDK (graphics mapper in vndk-sp-29)" test -f "$S/system/lib/vndk-sp-29/android.hardware.graphics.mapper@2.0.so"
check "A2DP audio module" test -f "$S/system/lib/hw/audio.a2dp.default.so"
check "Wi-Fi hotspot on wlan0" array_has "$S/system/framework/framework-res.apk" config_tether_wifi_regexs wlan0
check "16:9 default wallpaper (1080 px high)" png_height "$S/system/framework/framework-res.apk" res/drawable-sw720dp-nodpi-v13/default_wallpaper.png 1080
check "netd hook for hotspot priority" test -x "$S/system/bin/oem-iptables-init.sh"
check "hotspot downloads go best effort" grep -q -- "--ctdir REPLY" "$S/system/bin/oem-iptables-init.sh"
check "hotspot downloads shaped under the link rate" grep -q "htb rate 34mbit" "$S/system/bin/oem-iptables-init.sh"
check "su for root access in Developer options" test -x "$S/system/bin/su"
check "su daemon in the su domain" grep -q "seclabel u:r:su:s0" "$S/system/etc/init/superuser.rc"
check "Root access option in Settings" resource "$S/system/product/priv-app/Settings/Settings.apk" root_access "Root access"
check "SSH server service" grep -q "service sshd /system/bin/start-ssh" "$S/system/etc/init/sshd.rc"
check "sshd accepts keys from /data" grep -qx "StrictModes no" "$S/system/etc/ssh/sshd_config"
check "SSH server switch in Settings" resource "$S/system/product/priv-app/Settings/Settings.apk" ssh_server_title "SSH server"
check "right mouse button goes back" grep -q "^ro.input.right_button_back=1$" "$S/system/build.prop"
check "input reader reads ro.input.right_button_back" grep -qa "ro.input.right_button_back" "$S/system/lib/libinputreader.so"
check "init.d runner" test -x "$S/system/bin/sysinit"
check "init.d runner starts in the su domain" grep -q "seclabel u:r:su:s0" "$S/system/etc/init/sysinit.rc"
check "init.d scripts are executable" test -x "$S/system/etc/init.d/90userinit"

echo "--- vendor"
check "/data mounted by device path" grep -q "^/dev/block/mmcblk0p4 " "$V/etc/fstab.rpi3"
check "display mode script" test -f "$V/bin/rpi_resolution.sh"
check "V3D kept active" grep -q "v3d/power/control on" "$V/etc/init/hw/init.rpi3.rc"
check "wakelock held" grep -q "wake_lock rpi_no_suspend" "$V/etc/init/hw/init.rpi3.rc"
check "audio HAL audio.primary.rpi" test -f "$V/lib/hw/audio.primary.rpi.so"
# AOSP's handheld_vendor.mk always installs audio.primary.default too; the
# HAL loader takes audio.primary.<ro.board.platform> first.
check "audio.primary.rpi wins over the default HAL" grep -q "^ro.board.platform=rpi$" "$V/build.prop"
check "primary audio policy without a microphone" lacks "Built-In Mic" "$V/etc/primary_audio_policy_configuration.xml"
check "media codec list" test -f "$V/etc/media_codecs.xml"
check "OMX declared in the manifest" grep -q "<name>IOmxStore</name>" "$V/etc/vintf/manifest.xml"
check "keymaster declared in the manifest" grep -q "<name>IKeymasterDevice</name>" "$V/etc/vintf/manifest.xml"
check "wpa_supplicant" test -f "$V/bin/hw/wpa_supplicant"
check "ISupplicant declared in the manifest" grep -q "<name>ISupplicant</name>" "$V/etc/vintf/manifest.xml"
check "Wi-Fi feature" test -f "$V/etc/permissions/android.hardware.wifi.xml"
check "hostapd for the Wi-Fi hotspot" test -f "$V/bin/hw/hostapd"
check "IHostapd declared in the manifest" grep -q "<name>IHostapd</name>" "$V/etc/vintf/manifest.xml"
check "composer imports multi-planar video buffers" lacks "Multiplanar FBs are not supported" "$V/lib/hw/hwcomposer.drm_minigbm.so"
check "external camera provider" test -f "$V/bin/hw/android.hardware.camera.provider@2.4-external-service"
check "ICameraProvider external/0 declared in the manifest" grep -q "<instance>external/0</instance>" "$V/etc/vintf/manifest.xml"
check "external camera feature" test -f "$V/etc/permissions/android.hardware.camera.external.xml"
check "btlinux Bluetooth HAL" test -f "$V/bin/hw/android.hardware.bluetooth@1.0-service.btlinux"
check "no libbt Bluetooth HAL left" test ! -e "$V/etc/init/android.hardware.bluetooth@1.0-service.rc"
check "IBluetoothHci declared in the manifest" grep -q "<name>IBluetoothHci</name>" "$V/etc/vintf/manifest.xml"
check "Bluetooth feature" test -f "$V/etc/permissions/android.hardware.bluetooth.xml"
check "firmware licences next to the Bluetooth firmware" test -f "$V/firmware/brcm/LICENCE.broadcom_bcm43xx" -a -f "$V/firmware/brcm/LICENCE.cypress"
check "no unused Android Things graphics libraries" test ! -e "$V/lib/hw/gralloc.rpi.so" -a ! -e "$V/lib/hw/hwcomposer.rpi.so"
check "Bluetooth not listed as unavailable" lacks "android.hardware.bluetooth" "$V/etc/permissions/rpi_unavailable_features.xml"
check "A2DP in the audio policy" grep -q "a2dp_audio_policy_configuration.xml" "$V/etc/audio_policy_configuration.xml"
check "function keys as Android buttons" grep -q "^key 59    HOME$" "$V/usr/keylayout/Generic.kl"
check "screen stays landscape for portrait apps" grep -q 'fixedToUserRotation="2"' "$V/etc/display_settings.xml"
check "debug: boot log capture" test -f "$V/etc/init/init.debuglog.rc"
check "debug: adb over network" test -f "$V/etc/init/init.adbnet.rc"
check "debug: hardware watchdog" test -f "$V/etc/init/init.watchdog.rc"

echo "$fails check(s) failed"
[ $fails -eq 0 ]
