# 3. Kernel panics when Wi-Fi connects

## Symptom

Wi-Fi had no support at all in the public tree. With `wpa_supplicant` built for nl80211 and no vendor Wi-Fi HAL ([commit](https://github.com/Erica4fr/android_device_brcm_rpi-common/commit/c619b69)), the network could be saved but never connected while Ethernet was plugged in. That part is normal: Android 10 doesn't bring Wi-Fi up when Ethernet scores higher. Unplugging the cable, though, froze the board completely, with nothing on screen and no log.

## Catching a panic that leaves no trace

The boot log capture on the SD card syncs every second, which wasn't enough to keep the last moments. At that point there was no serial cable either. Two things filled the gap:

- **pstore (ramoops).** `mem=767M` keeps the kernel away from the last megabyte below 768 MB, and `ramoops.mem_address=0x2ff00000 ramoops.mem_size=0x100000` stores the console there. RAM keeps its contents across a warm reset.
- **The hardware watchdog.** `watchdogd 5 10` pets `bcm2835-wdt`, whose timeout can't go past 15 s. With `panic=10`, a panic or a hard hang resets the board by itself, and the next boot finds the log in `/sys/fs/pstore`.

To check it, I crashed the kernel on purpose with `echo c > /proc/sysrq-trigger`, and `console-ramoops-0` showed `sysrq: Trigger a crash` after the reset ([commit](https://github.com/Erica4fr/android_device_brcm_rpi3/commit/fc648ac)).

## First panic

```
Unable to handle kernel NULL pointer dereference at virtual address 00000e88
Internal error: Oops: 5 [#1] PREEMPT SMP ARM
PC is at brcmf_p2p_send_action_frame+0x414/0x960
[<c075ccd8>] (brcmf_p2p_send_action_frame) from [<c0753614>] (brcmf_cfg80211_mgmt_tx+0x1bc/0x2b0)
[<c0753458>] (brcmf_cfg80211_mgmt_tx) from [<c0c4e830>] (cfg80211_mlme_mgmt_tx+0x114/0x3e0)
[<c0c4e71c>] (cfg80211_mlme_mgmt_tx) from [<c0c3ff80>] (nl80211_tx_mgmt+0x280/0x3a8)
```

When it connects, Android sends GAS/ANQP queries (Passpoint), which are 802.11 action frames. brcmfmac routes them through its P2P code, which assumes a P2P device interface exists. With `p2p_disabled=1` in `wpa_supplicant` there is none, and on the social channels (1, 6 and 11) the driver read `bss_idx[P2PAPI_BSSCFG_DEVICE].vif->saved_ie` through a NULL `vif`. `brcmf_p2p_tx_action_frame` also used `vif->ifp` without a check.

The fix checks `vif` before reading `saved_ie`, and passes the requesting interface down so the frame is sent on it when there is no P2P device ([commit](https://github.com/Erica4fr/android_kernel_brcm_rpi/commit/d5aad44)).

## Second panic

With that fixed, the next attempt panicked one step further:

```
Unable to handle kernel NULL pointer dereference at virtual address 00000000
Internal error: Oops: 805 [#1] PREEMPT SMP ARM
PC is at wait_for_common+0x9c/0x17c
[<c0c9d1d8>] (wait_for_common) from [<c0c9d394>] (wait_for_completion_timeout+0x1c/0x20)
[<c0c9d378>] (wait_for_completion_timeout) from [<c075cf54>] (brcmf_p2p_send_action_frame+0x27c/0x97c)
```

`send_af_done`, `wait_next_af`, `act_frm_scan` and `afx_work` were only initialized when the P2P device was created, so the driver waited on a completion that had never been set up. Moving the four initializations to `brcmf_p2p_attach`, which always runs, fixed it ([commit](https://github.com/Erica4fr/android_kernel_brcm_rpi/commit/853397d)).

## Result

With Ethernet unplugged, `wlan0` connects, gets an address over DHCP and becomes the default network, with no ping loss and no brcmfmac errors. adb works over Wi-Fi.

## What I should have searched first

Both crashes were already fixed in mainline Linux, under two CVE numbers that don't map one to one onto my two panics:

- [CVE-2026-90345](https://www.cve.org/CVERecord?id=CVE-2026-90345), "wifi: brcmfmac: fix P2P action frame handling without device vif", published in September 2026, covers the first panic. Its fix checks the P2P device's saved IEs before using them for the peer channel search, which is the NULL read of `saved_ie`. It also makes the action frame abort fall back to the primary vif; that function doesn't exist yet in 4.19.
- [CVE-2025-40321](https://www.cve.org/CVERecord?id=CVE-2025-40321), "wifi: brcmfmac: fix crash while sending Action Frames in standalone AP Mode", published in December 2025, fixes two things. It always sends the `actframe` IOVAR on the vif of the interface that asked for the frame, so with no P2P interface it goes out on the AP one. That is the other half of my first fix, which only does it when there is no P2P device. It also moves `init_completion()` for `send_af_done` from `brcmf_p2p_create_p2pdev()` to `brcmf_p2p_attach()`, which is the second panic. My fix moves that one and the three other initializations as well.

The 4.19 tree simply predates them. I found them only after writing my own patches. Searching a CVE database for the file name (`brcmfmac/p2p.c`) or the mailing list for the function in the panic would have turned them up in minutes. Since then, before writing code for a bug, I first search older trees for the same board, AOSP, the kernel mailing lists and CVE databases, and the history of the file in newer Raspberry Pi kernels, and I note in each case what I searched.
