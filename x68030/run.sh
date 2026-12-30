#!/bin/bash
# run.sh: the disks in build/media in pix68k, in a window: X68030, 68882,
# 12 MB. On copies kept in build/run/live (NEW=1: fresh ones).
cd "$(dirname "$0")"
d=build/run/live; mkdir -p $d/states
for i in 1 2; do [ -f $d/id$i.hds ] && [ -z "$NEW" ] || cp build/media/nugget-id$i.hds $d/id$i.hds; done
[ -f $d/pix68k.cfg ] || echo '# run.sh' > $d/pix68k.cfg
exec ${EMU:-build/emu/pix68k-new} --cpu 68030 --ram 12 --high-mem 0 --local-mem 0 --write-back \
  --config $d/pix68k.cfg --sram $d/sram.dat --state-dir $d/states --ipl build/emu/iplrom30.dat -r build/emu/roms \
  --sc 0 build/media/nugget-id0.hds --sc 1 $d/id1.hds --sc 2 $d/id2.hds "$@"
