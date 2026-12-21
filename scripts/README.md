# Scripts

The scripts I used to build and check every image. They run on Ubuntu 22.04 (under WSL 2 here). The steps that touch the image need root, because they use loop devices and mounts.

| Script | Runs as | What it does |
|---|---|---|
| `build.sh` | user | Builds the targets `mkimg.sh` needs, or the ones given, with `lunch lineage_rpi3-userdebug`, and keeps the full log next to the tree. |
| `make-image.sh` | root | Runs the tree's `mkimg.sh`, moves the image to an images folder and lists the boot partition. |
| `debug-image.sh` | root | Adds the debug options to `cmdline.txt`, sets `resolution.txt` and renames the image. |
| `check-image.sh` | root | Mounts the image and checks that each fix is inside, one `ok` or `FAIL` per line. |
| `compress.sh` | user | Compresses with xz, tests the archive, writes the SHA-256 and can copy both somewhere else. |

## A debug image, start to finish

```bash
scripts/build.sh build                       # log in ~/android/build.log
sudo scripts/make-image.sh ~/android/lineage
IMG=~/android/images/lineage-17.1-$(date +%Y%m%d)-rpi3
sudo scripts/debug-image.sh $IMG.img $IMG-debug.img 1366x768
sudo scripts/check-image.sh $IMG-debug.img ~/android/lineage
scripts/compress.sh $IMG-debug.img
```

## An image to share

`build.sh` trusts the build machine's adb key whenever `~/.android/adbkey.pub` exists, and the build records the host name. For an image other people will use:

```bash
scripts/build.sh installclean installclean
RPI_ADB_KEYS=none BUILD_HOSTNAME=android-build scripts/build.sh build
sudo scripts/make-image.sh ~/android/lineage
sudo scripts/check-image.sh ~/android/images/lineage-17.1-$(date +%Y%m%d)-rpi3.img ~/android/lineage
```

`check-image.sh` should print `adb_keys: none built in`. Skip `debug-image.sh`: without it the image starts at 1280x720 and has no debug options in `cmdline.txt`.

Notes:

- When a module is dropped from the build, its old files stay in `out/` and end up in the next image. Run `scripts/build.sh installclean installclean` before building.
- From Windows, call them as `wsl.exe -e bash script.sh ...`. `wsl.exe -- bash -c '...'` expands `$VARIABLES` in the outer shell.
- `check-image.sh` compares `zImage` with the tree's last kernel build, so it fails on an image built before the kernel was rebuilt. That is on purpose.
