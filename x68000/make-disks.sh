#!/bin/bash
# On the host, after the builds: the X68000's SCSI disks, in build/media:
#   nugget-id0.hds  boot: linux-pro68k's IPL and the kernel (the root in it)
#   nugget-id1.hds  the Mac (HFS) disk: the apps and games
# PY: a Python with machfs (default build/venv's). PRO68K: linux-pro68k.
set -e
cd "$(dirname "$0")"
PY=${PY:-build/venv/bin/python} PRO68K=${PRO68K:-$HOME/src/github.com/j3tm0t0/linux-pro68k}
mkdir -p build/media build/out
rm -rf build/out/apps
docker cp -q nugget-x68000-nugdesk:/work/out/. build/out
docker cp -q nugget-x68000-nugdesk:/work/apps build/out/apps
rm -f build/media/nugget-id0.{hds,json}
python3 "$PRO68K/scripts/make-standalone-media.py" --ipl build/out/ipl.bin --kernel build/out/linux.bin --output build/media/nugget-id0.hds >/dev/null
$PY mkhfs.py build/out/apps build/media/nugget-id1.hds
ls -l build/media
