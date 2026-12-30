#!/bin/bash
# In the nugget-x68k-nugdesk container: the two SCSI disks for the X68030, in
# /nugget/x68030/build/media:
#   nugget-id0.hds  boot: IPL, stage2 and the kernel (/work/out/linux.bin)
#   nugget-id1.hds  root: ext2 from /work/rootfs
#   nugget-id2.hds  swap, 8 MB (SWAP_MB) (a file on the ext2 root would be
#                   sparse: mke2fs -d copies the zeros as holes)
set -e
X=/nugget/x68030
M=$X/build/media
mkdir -p $M
CMDLINE=${CMDLINE:-$X/configs/cmdline}
python3 $X/boot/build-boot-disk.py /work/out/linux.bin /work/out/System.map $CMDLINE $M/nugget-id0${ID0SUFFIX:-}.hds --ram-mib ${RAM_MB:-12}
# and the same for the other screens (x68k_video=): 512x512 in 256 colors,
# 768x512 in 16, 1024x848 interlaced and 640x480 in 1 bit
for m in 8 16c 18 19; do
  sed "s/x68k_video=[^ ]*/x68k_video=$m/" $CMDLINE > /tmp/cmdline-$m
  python3 $X/boot/build-boot-disk.py /work/out/linux.bin /work/out/System.map /tmp/cmdline-$m $M/nugget-id0-$m.hds --ram-mib ${RAM_MB:-12} >/dev/null
done
R=/work/rootfs
rm -f $M/nugget-id1.hds
mke2fs -q -t ext2 -L nugget-root -E root_owner=0:0 -d $R $M/nugget-id1.hds ${ROOT_MB:-64}M
echo "$M/nugget-id1.hds: root $(du -sk $R | cut -f1) KB"
rm -f $M/nugget-id2.hds
dd if=/dev/zero of=$M/nugget-id2.hds bs=1M count=${SWAP_MB:-8} status=none
mkswap -L nugget-swap $M/nugget-id2.hds >/dev/null
