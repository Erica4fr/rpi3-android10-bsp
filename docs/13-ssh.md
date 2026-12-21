# 13. SSH never accepted a key

## Symptom

LineageOS 17.1 ships OpenSSH's `sshd` and a `start-ssh` script that creates host keys in `/data/ssh`, but no service runs them and nothing turns them on. Starting `start-ssh` by hand, with a key in `/data/ssh/authorized_keys`, every login was refused:

```
root@192.168.0.120: Permission denied (publickey,keyboard-interactive).
```

## What I searched first

- The lineage-14.1, 15.1 and 16.0 branches for the Pi 3, and raspberry-vanilla: no SSH setup in any of them.
- LineageOS's `vendor/lineage` from cm-14.1 to 17.1: `lineage-ssh.rc` only creates `/data/ssh` and `/data/ssh/empty`. There never was a service.
- The history of LineageOS's `android_external_openssh`, where a 2018 commit, `3a38197ddb27` ("Disable StrictModes"), looked like the answer.

## The cause

Running a second `sshd` in debug mode on another port showed why the key was refused:

```
debug1: trying public key file /data/ssh/authorized_keys
Authentication refused: bad ownership or modes for directory /data
```

With `StrictModes` on, sshd checks the owner and mode of every directory on the way to `authorized_keys`, and on Android `/data` belongs to `system` with mode 0771. No key under `/data` can pass. LineageOS's 2018 commit turned `StrictModes` off in `sshd_config`, but Android installs `sshd_config.android`: the `sshd_config` module is built from it. Up to LineageOS 22.2, the installed file still has no `StrictModes` line. With `-o StrictModes=no` on the command line, root logged in.

## The fix

- `StrictModes no` in `sshd_config.android`, in a fork of `android_external_openssh` ([commit](https://github.com/Erica4fr/android_external_openssh/commit/b56e39c)).
- An `sshd` service that runs `start-ssh` and follows `persist.sys.sshd`, only in debuggable builds. sshd runs as root to switch users, in the `su` domain, which only exists on userdebug and eng builds ([commit](https://github.com/Erica4fr/android_device_brcm_rpi-common/commit/f68bba0)).
- An "SSH server" switch in Developer options, below Local terminal, that sets the property. Only the admin user can change it, and turning Developer options off clears it ([commit](https://github.com/Erica4fr/android_packages_apps_Settings/commit/657e1d2)).

## Result

From WSL, with an ed25519 key in `/data/ssh/authorized_keys`:

```
uid=0(root) gid=0(root) groups=0(root), context=u:r:su:s0
```

Switching it off stops sshd, and the next connection is refused. With the switch on, sshd comes back by itself after a reboot. On a freshly flashed card, the first connection has to wait about 5 s while `start-ssh` creates the host keys.

Logins as `shell` are refused, which is expected: `authorized_keys` belongs to root with mode 600, and sshd reads it as the user logging in. Turning Developer options off also stops adb, so I didn't test that path on the board.
