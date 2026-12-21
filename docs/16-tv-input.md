# 16. A TV, a keyboard and no buttons

## Symptom

The Pi has no Home, Back or volume buttons, and a TV has no touch screen. With a keyboard and a mouse, the only way to go home or back was to aim the mouse at the navigation bar. The function keys did nothing, and neither did the right mouse button in most apps.

Apps that ask for portrait were worse: one of them rotated the whole display to 768x1366, so on the TV the picture turned sideways.

## What I searched first

- The lineage-rpi trees for the Pi 3 (14.1 to 17.1) and the Pi 4 (17.1): no key layouts. The 14.1 and 15.1 framework overlays set `config_forceDefaultOrientation`; 16.0 and 17.1 don't. lineage-rpi's `frameworks_native` fork only has a 14.1 branch, with nothing about the mouse.
- KonstaKANG's LineageOS 17.1 page: F1 Home, F2 Back, F3 Recents, F4 Menu, F5 Power, F11 and F12 for the volume, "map right mouse button to back key" and "bring back forced landscape orientation". That code was in the private repository.
- GitHub for the right mouse button: Rockchip's TV box trees changed `frameworks_native` in 2018 ("Box: set mouse right button as back key").
- AOSP 10's window manager, to see what happened to `config_forceDefaultOrientation`.

## Function keys

Android picks a key layout for each input device: a file named after its vendor and product IDs, then one named after the device, then `Generic.kl`. It looks in `/odm`, `/vendor` and `/system`, in that order. A copy of `Generic.kl` in `/vendor/usr/keylayout` therefore wins for every keyboard that has no layout of its own, without touching the framework. The copy changes seven lines:

| Key | Android key |
|---|---|
| F1 | Home |
| F2 | Back |
| F3 | Recents |
| F4 | Menu |
| F11 | Volume down |
| F12 | Volume up |

F5 started as Power, as in KonstaKANG's build. On the real keyboard, a few presses switched the display off and on within a second, and vc4 stalled:

```
PowerManagerService: Going to sleep due to power_button (uid 1000)...
PowerManagerService: Waking up from Dozing (uid=1000, reason=WAKE_REASON_POWER_BUTTON, ...)
PowerManagerService: Going to sleep due to power_button (uid 1000)...
SurfaceFlinger: Faking VSYNC due to driver stall
[  610.393811] [drm:drm_atomic_helper_wait_for_flip_done] *ERROR* [CRTC:168:crtc-2] flip_done timed out
```

The picture only came back after a reboot. It's the same `flip_done` stall as in the known issues, so F5 stays F5 ([commit](https://github.com/Erica4fr/android_device_brcm_rpi-common/commit/5b56f9c)).

The test keyboard, a Logitech K400 Plus, sends media keys on F5 to F12 unless Fn is held: F5 is Search, F11 Play/Pause and F12 Next track. Those still work as media keys, and with Fn, F11 and F12 change the volume.

## Right mouse button

A key layout can't remap a mouse button. The keyboard mapper skips the `BTN_MOUSE` range, and the cursor mapper hard-codes it in `CursorButtonAccumulator`: `BTN_RIGHT` is the secondary button, while `BTN_BACK` and `BTN_SIDE` are the Back button. `synthesizeButtonKeys()` already turns the Back button into a Back key press, so the change only has to report `BTN_RIGHT` as Back.

Rockchip does that by reading `ro.target.product` with `property_get()` on every call to `getButtonState()`, into a buffer it allocates and never frees. My version reads a new `ro.input.right_button_back` property once, when the device is reset, and defaults to off ([commit](https://github.com/Erica4fr/android_frameworks_native/commit/dea2325)). rpi-common sets it to 1 ([commit](https://github.com/Erica4fr/android_device_brcm_rpi-common/commit/fe6bacc)).

## Orientation

Android 10 dropped `config_forceDefaultOrientation`. Its replacement is the window manager's per-display "fixed to user rotation": the display keeps the rotation the user chose and ignores what apps ask for. `DisplayRotation` only turns it on by itself for cars, TVs and PCs. Declaring the Pi a TV (`android.software.leanback`) would get it, but it also changes how many apps behave.

There is a cleaner way in. On first boot, when `/data/system/display_settings.xml` doesn't exist yet, `DisplayWindowSettings` copies `/vendor/etc/display_settings.xml` there, so a vendor can ship initial settings. Mine turns the setting on for the built-in display ([commit](https://github.com/Erica4fr/android_device_brcm_rpi-common/commit/c730e4e)):

```xml
<display name="local:0" fixedToUserRotation="2" />
```

## Testing

To test without pressing keys by hand, `sendevent` writes events into the `/dev/input` node of the real keyboard and mouse, so Android reads them as coming from those devices and uses their layout. A script opens a Settings screen and checks where each key leaves it:

| Test | Before | After |
|---|---|---|
| F1 from Settings | stays in Settings | home screen |
| F2 from Display settings | stays | back to Settings |
| Right click from Display settings | stays | back to Settings |
| F11 at volume 8 | 8 | 7 |
| F12 at volume 8 | 8 | 9 |

For the orientation, I needed an app that asks for portrait. A manifest is enough: its only activity is the framework's own `android.app.Activity`, with `android:hasCode="false"` and `screenOrientation="portrait"`. It was built with `aapt2` and signed with the tree's test key. With it in front, the display went to 768x1366 before the change and stays at 1366x768 after it, with the app upright in the middle:

![A portrait-only app on the TV, upright, with black bars at the sides](../images/portrait-app-on-tv.png)

## Result

On the real keyboard, F1 to F4 work without Fn, F11 and F12 work with Fn, and right clicks go back from both a USB mouse and the keyboard's touchpad. `check-image.sh` checks the key layout, the property, the string in `libinputreader.so` and the display setting.
