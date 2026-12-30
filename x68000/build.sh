#!/bin/bash
# On the host: everything, after setup-build.sh (README.md)
set -e
cd "$(dirname "$0")"
mkdir -p build
for s in build-userland build-kernel; do
  docker exec nugget-x68000-nugdesk /nugget/x68000/$s.sh > build/$s.log 2>&1 || { tail -30 build/$s.log; exit 1; }
  grep -E 'GOT slot|left out' build/$s.log || true
done
./make-disks.sh | tail -4
