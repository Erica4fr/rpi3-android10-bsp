# 14. Root access for apps was gone

## Symptom

KonstaKANG's LineageOS 17.1 builds had a "Root access" option in Developer options. The public tree had none. LineageOS 17.1 only offers "Rooted debugging", which makes adbd run as root, and the only `su` it can build is AOSP's, which allows root and shell and refuses every app. A Terminal app couldn't become root.

## What I searched first

- KonstaKANG's page for the Pi 3 build: "Settings -> System -> Developer options -> Root access", with the warning that LineageOS no longer has root management for applications.
- LineageOS 16.0, where root for apps came from three pieces: the `su` with its daemon in `android_system_extras_su`, `RootAccessPreferenceController` in Settings, and an `su.te` policy in `device/lineage/sepolicy`. LineageOS 17.1 dropped all three.
- `android_system_extras_su` still has a `lineage-17.0` branch that no release used.
- AppOps in Android 10, because that `su` asks AppOps before granting root.

## Adapting the LineageOS 17.0 su

I forked `android_system_extras_su` from its `lineage-17.0` branch, keeping its history, and made four changes ([commits](https://github.com/Erica4fr/android_system_extras_su/commits/lineage-17.1-rpi3)):

1. **No AppOps.** `AppOpsManager::OP_SU` no longer exists in Android 10's frameworks, so `appops-wrapper.cpp` didn't build. Without it there is no per-app grant: an app that gets past `access_disabled()`, which already checks that root is on for apps, gets root, and the log names the package.
2. **Next to the AOSP su.** AOSP's `su` already owns the module name `su` and `/system/xbin/su`, and the build defines install rules for every module, so a second one fails with "overriding commands for target". This one is the module `lineage-su`, installed as `/system/bin/su`, which comes first in `PATH`. `fs_config` already gives `/system/bin` mode 0755. AOSP's entry for `/system/xbin/su` is 04750 root:shell, which apps couldn't run.
3. **The su domain for the daemon.** LineageOS 17.1 has no `sudaemon` type, so the daemon runs in AOSP's `su` domain, which exists on the debuggable builds where root is offered.
4. **The daemon also runs for "ADB only".** Every `su` goes through the daemon, including one started from `adb shell`. On 16.0, "ADB only" meant adbd as root, so the daemon could stop; on 17.1 that is "Rooted debugging", and "ADB only" can only mean `su` from `adb shell`.

`rpi-common` adds `lineage-su` to debuggable builds ([commit](https://github.com/Erica4fr/android_device_brcm_rpi-common/commit/f630cc8)).

## The option in Settings

I ported `RootAccessPreferenceController`, its warning dialog and the strings from 16.0, with the Spanish translations that came with them ([commit](https://github.com/Erica4fr/android_packages_apps_Settings/commit/bdfa93e)). The dialog moved from the framework fragments to androidx, as 17.1's `EnableAdbWarningDialog` does. The option only shows when `/system/bin/su` exists, and the "Manage root accesses" screen stayed out, since there is no AppOps op behind it.

## Result

On the board, each value of the option tested with `su -c id` from `adb shell` (uid 2000, with adbd not running as root) and from the Terminal app (uid 10083):

| Root access | Daemon | adb shell | Terminal app |
|---|---|---|---|
| Apps and ADB | running | root | root |
| Apps only | running | refused | root |
| ADB only | running | root | refused |
| Disabled | stopped | `su` not found | `su` not found |

With root access off, `su` isn't just refused, it disappears. While debugging that, I found that this kernel carries LineageOS's `su_visible()` patch in `fs/readdir.c` and `fs/namei.c`, which hides any file called `su` from processes that aren't root or system unless an `su` daemon is running.

With SELinux enforcing, `/system/bin/su` would need the `su_exec` label and apps would need rules to talk to the daemon. SELinux stays permissive on this build for now.
