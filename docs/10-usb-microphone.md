# 10. USB microphones made the recording app abort

## Symptom

With a FIFINE USB microphone plugged in, the Recorder app closed the moment it started recording. The tombstone pointed at the audio client library:

```
Abort message: 'ubsan: mul-overflow'
      #03 pc 0002ffcd  /system/lib/libaudioclient.so (android::AudioRecord::getMinFrameCount(unsigned int*, unsigned int, audio_format_t, unsigned int)+264)
```

UBSan, the undefined behavior sanitizer that AOSP builds the media code with, had caught an integer overflow and stopped the process on purpose.

## What I searched first

- AOSP's reference audio HAL in `libhardware` (`audio_hw.c`), the template for this board's own HAL from [case 5](05-audio.md).
- AOSP's USB audio HAL, which handles the microphone itself.
- `AudioFlinger::getInputBufferSize()` and the HIDL glue between AudioFlinger and the HALs in Android 10.

## The cause

The recording goes through `audio.usb.default`, but before opening it, `AudioRecord::getMinFrameCount()` asks AudioFlinger for the input buffer size, and `AudioFlinger::getInputBufferSize()` always asks the primary HAL. This board's primary HAL has no microphone, and its `get_input_buffer_size` answered 0.

In Android 10, when the HAL answers 0, the HIDL layer leaves the result untouched, and AudioFlinger returns its local variable without ever setting it (`size_t frames;`). `AudioRecord` multiplied that garbage by two, and UBSan caught the overflow. The reference HAL in `libhardware` never runs into this: it has no microphone either, but it still answers 20 ms worth of frames.

## The fix

The primary HAL now answers 20 ms of the requested format, like the reference HAL: frames for 20 ms at the requested rate, times the channels and the sample size ([commit](https://github.com/Erica4fr/android_device_brcm_rpi-common/commit/65dbb8e)).

## Result

A loopback test, since the board has a TV for a speaker and a microphone sitting next to it: `tinyplay` played a 1 kHz tone through the TV while Recorder recorded through the FIFINE. In the recording, the energy at 1 kHz went from about 1 without the tone to between 475 and 1362 with it, roughly 30 dB above the noise of the case fan nearby, while a control frequency stayed flat.

## A limit that remains

Android 10 uses a single USB audio device, the last one connected (`mIsSingleMode` in `UsbAlsaManager`). The Logitech C525 webcam from [case 11](11-usb-webcam.md) has a microphone too, so if it enumerates after the FIFINE, recordings use the webcam. AOSP's `main` branch has `ro.audio.multi_usb_mode` for this, off by default.
