#!/bin/bash
# In the nugget-x68030 container: patch /work/linux-7.3.4 (once), copy the
# BSP in, build. Output in /work/out: linux.bin, System.map, kernel.config.
set -e
X=/nugget/x68030
L=/work/linux-7.3.4
O=/work/kbuild
mkdir -p /work/out
python3 $X/kernel/patch-kernel.py $L
cd $L
make -s O=$O ARCH=m68k CROSS_COMPILE=m68k-linux-gnu- allnoconfig KCONFIG_ALLCONFIG=$X/configs/kernel.config
make -s O=$O ARCH=m68k CROSS_COMPILE=m68k-linux-gnu- -j8 vmlinux
m68k-linux-gnu-objcopy -O binary $O/vmlinux /work/out/linux.bin
cp $O/System.map /work/out/System.map
cp $O/.config /work/out/kernel.config
ls -l /work/out/linux.bin; m68k-linux-gnu-size $O/vmlinux
