# 12. Wi-Fi hotspot: the slowest queue, then a long one

## Turning it on

Android 10 needs two things for a Wi-Fi hotspot, and the build had neither: `hostapd`, and a Wi-Fi interface in `config_tether_wifi_regexs`, which is empty by default. I built hostapd for nl80211 with its HIDL service, declared `IHostapd` 1.1 in the vendor manifest and let `wlan0` tether ([commit](https://github.com/Erica4fr/android_device_brcm_rpi-common/commit/a1a2b84)). There is no vendor Wi-Fi HAL, so `WifiNative` runs the access point on the same `wlan0` as the client: while the hotspot is on, the device reaches the internet over Ethernet.

For testing, the PC joined the hotspot with the motherboard's Wi-Fi card while its Ethernet cable kept everything else running. With no internet in the way (the Pi sending raw data with `nc`), the link carried 28.6 Mbit/s.

## Symptom 1: downloads at a third of the link

Through the hotspot, a single download from Cloudflare ran at about 10 Mbit/s. Four in parallel reached 22.5, with CPU0 at 21 % and no drops, so neither the CPU nor the forwarding path was the limit.

`tcpdump` on the Pi showed every forwarded packet marked the same way, on `eth0` and on `wlan0`:

```
    400 tos 0x88
---wlan0
    200 tos 0x88
```

`0x88` is DSCP AF41. The ISP marks every download that way. For forwarded IPv4, `ip_forward()` turns the TOS byte into `skb->priority` with the old TOS meaning, where that value means "bulk" (`TC_PRIO_BULK`, 2). brcmfmac keeps any priority from 1 to 7, and priority 2 is the background access category, the one the firmware serves last. Forcing each priority on the same download with `CLASSIFY` showed the difference (three runs each):

| Access category | Mbit/s |
|---|---|
| Background (as marked) | 10.9 |
| Video | 20.2 |
| Best effort | 26.8 |

DSCP set by another network says nothing about a hotspot client's Wi-Fi traffic, and home routers often clear it at the WAN for that reason. netd runs `/system/bin/oem-iptables-init.sh` at startup, right after it creates its `oem_*` chains, so I used that hook to set best effort on packets leaving `wlan0` in the conntrack REPLY direction, which is the traffic going back to connections the clients opened ([commit](https://github.com/Erica4fr/android_device_brcm_rpi-common/commit/695de07)). Downloads went from 11–14 to about 30 Mbit/s.

Along the way I backported an upstream brcmfmac fix that lets every access category borrow firmware credits, not only best effort. It made no measurable difference here, since background has no lower category to borrow from, so I left it out.

## Symptom 2: a long queue under load

With a download running, the ping from the client to the Pi went from 4 to about 27 ms. The kernel's queue on `wlan0` stayed empty the whole time.

brcmfmac is a FullMAC driver, so it doesn't get mac80211's per-station queues with fq_codel, and neither mainline nor Raspberry Pi's kernels have changed its queue limits since 2016. I measured four changes on the host side, and none lowered the latency:

- fq_codel as the default qdisc;
- lower flow-control watermarks in brcmfmac's firmware signalling (with `fcmode` 0, the default, that queue isn't even used);
- lower `TXHI`/`TXLOW` thresholds on the SDIO bus (the queue moved into fq_codel, but latency stayed and throughput dropped by about 8 %);
- firmware credit flow control (`brcmfmac.fcmode=2`).

The queue was in the firmware, which holds whatever the bus gives it and sends it in long aggregates. The one thing that helped is what routers do with SQM: send slightly less than the link carries, so the firmware never builds a queue and the queue stays in fq_codel. The same netd hook now shapes traffic to hotspot clients, which Android 10 always puts on `192.168.43.0/24`, to 34 Mbit/s with HTB and fq_codel. Everything else on `wlan0` goes through a class with no limit ([kernel](https://github.com/Erica4fr/android_kernel_brcm_rpi/commit/cdbe8d707), [hook](https://github.com/Erica4fr/android_device_brcm_rpi-common/commit/4395460)).

## Result

Measured the same day, with the DSCP fix in both cases:

| | Download | Ping to the Pi under load |
|---|---|---|
| No shaper | 37–38 Mbit/s | 27 ms |
| 34 Mbit/s shaper | 30–31 Mbit/s | 16–17 ms |

The shaped class carried 311 MB of a test and the other one 29 packets. The ping to the internet under load varied between 45 and 116 ms from one run to the next, because the router and the ISP also queue during a download: the PC's own ping over Ethernet rose from about 15 to 38 ms without going through the Pi at all.
