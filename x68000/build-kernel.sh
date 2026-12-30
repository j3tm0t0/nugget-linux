#!/bin/bash
# In the nugget-x68000-nugdesk container, after build-userland.sh (its root is in
# the kernel): linux-pro68k's kernel with Nugget's additions, and its boot
# loader. Out: /work/out/linux.bin, ipl.bin.
set -e
. /nugget/x68000/env.sh
L=$W/linux-7.3.4 O=$W/kbuild
mkdir -p $O $W/out
cp /pro68k/kernel/x68k* $L/arch/m68k/68000/
# (its SCSI driver as it was before linux-pro68k's #128: the faster one waits
# for an interrupt our pix68k doesn't give when a disk answers short, and the
# boot stalls there. SCSI_REF=HEAD: the current one, for the real machine)
git -c safe.directory='*' -C /pro68k show ${SCSI_REF:-a193de4^}:kernel/x68k-scsi.c > $L/arch/m68k/68000/x68k-scsi.c
python3 $X/kernel/patch-kernel.py $L
cat /pro68k/configs/x68k.config /pro68k/configs/storage/ext2.kernel.config $X/configs/kernel.frag > $W/kernel-seed.config
MK="make -s -C $L O=$O ARCH=m68k CROSS_COMPILE=m68k-linux-gnu-"
$MK allnoconfig KCONFIG_ALLCONFIG=$W/kernel-seed.config 2>&1 | grep -v 'override: reassigning' || true
$MK -j8 vmlinux
m68k-linux-gnu-objcopy -O binary $O/vmlinux $W/out/linux.bin
m68k-linux-gnu-as -m68000 -o /tmp/ipl.o /pro68k/bootloader/standalone/ipl.S
m68k-linux-gnu-ld -Ttext=0x2000 -e _start -o /tmp/ipl.elf /tmp/ipl.o
m68k-linux-gnu-objcopy -O binary /tmp/ipl.elf $W/out/ipl.bin
ls -l $W/out
