# 5. No sound

Audio needed three separate fixes, and each one hid the next.

## What the hardware offers

With the tinyalsa tools built and pushed to the board:

| Card | Device | What it is | Formats |
|---|---|---|---|
| 0 `bcm2835 ALSA` | 0 | Follows the `PCM Playback Route` control (auto, headphones, HDMI) | U8, S16_LE |
| 0 `bcm2835 ALSA` | 1 | HDMI, through the VideoCore firmware | S16_LE |
| 1 `vc4-hdmi` | 0 | HDMI, through the vc4 KMS driver | IEC958_SUBFRAME_LE only |

The vc4 card takes only IEC958 subframes: 32-bit words with a preamble, channel status bits and parity, which on desktop Linux alsa-lib's `iec958` plugin builds in software. Android 10's tinyalsa can't even open that format. A test tone through card 0, device 1 played on the TV, though, even with vc4 driving the display. A tone through device 0 with the route set to headphones played on the jack. That settled the design.

## 1. An audio HAL

The primary HAL was AOSP's stub, which plays nothing. `system.prop` already had `audio.pcm.card=0` and `audio.pcm.device=1`, but no public code read them.

`audio.primary.rpi` is about 400 lines of C:

- Playback only, 48 kHz stereo 16-bit, through tinyalsa, with periods of 1024 frames × 4 (about 85 ms).
- Reads `audio.pcm.card` and `audio.pcm.device` each time the output leaves standby, so `setprop audio.pcm.device 0` switches to the jack on the next playback.
- With device 0 it pins `PCM Playback Route` to headphones. On auto, that route picks HDMI whenever a display is connected.
- Reports `get_presentation_position` from `pcm_get_htimestamp`, which video players need for A/V sync.
- Leaves the volume to AudioFlinger. The audio policy declares no microphone, because the board has none.

[Commit](https://github.com/Erica4fr/android_device_brcm_rpi-common/commit/aca7276)

## 2. No decoder at all

With the HAL in place, the music player still failed:

```
E OmxInfoBuilder: IOmxStore reports parsing error.
E NuPlayerDecoder: Failed to create audio/raw decoder
E NuPlayer: received error(0x80000000) from audio decoder, flushing(0), now shutting down
```

Not even a WAV file could play. Android 10's `MediaCodecList` runs the OMX builder first and the Codec2 one second, and stops at the first error. The OMX store fails when `/vendor/etc/media_codecs.xml` doesn't exist, so the software decoders that ship in the `com.android.media.swcodec` APEX (MP3, AAC, Opus, FLAC, H.264, VP9 and more) never got listed. The OMX service was also running without being able to register, because the manifest didn't declare it.

An empty `media_codecs.xml` plus `IOmx` and `IOmxStore` in the manifest were enough. After that, `Codec2InfoBuilder` adds every type, `audio/raw` included ([commit](https://github.com/Erica4fr/android_device_brcm_rpi-common/commit/3a1088d)).

## 3. Too quiet to hear

The HAL was now writing frames, yet the TV stayed silent. AudioFlinger's track dump showed the reason: a gain of −33 dB. Media volume starts at 5 of 15, a phone default, and on the speaker curve that is −33 dB. Raising it to 15 brought the track to 0 dB, and the music came through. Since the TV has its own volume control, media volume now defaults to the maximum ([commit](https://github.com/Erica4fr/android_device_brcm_rpi-common/commit/57f4a2d)).

## Result

A melody played from LineageOS's Eleven sounds on the TV over HDMI and, after `setprop audio.pcm.device 0`, on headphones in the jack.

Still open: using the vc4 card would need the IEC958 framing in the HAL. So far the firmware's HDMI path has held up, including after the composer restarted and vc4 set the mode again.
