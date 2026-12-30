#!/bin/bash
# On the host, after build-nugdesk.sh: build/media/nugget-id3.hds, the Mac
# (HFS) disk "Nugget HD" with the apps and games, for SCSI ID 3.
# PY: a Python with machfs (python3 -m venv build/venv; build/venv/bin/pip
# install machfs).
set -e
cd "$(dirname "$0")"
PY=${PY:-build/venv/bin/python}
mkdir -p build/media; rm -rf build/apps
docker cp -q nugget-x68030:/work/apps build/apps
$PY ../x68000/mkhfs.py build/apps build/media/nugget-id3.hds
