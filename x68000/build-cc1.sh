#!/bin/bash
# In the nugget-x68000-nugdesk container, once, before setup-build.sh: linux-pro68k's
# gcc made again with docker/patches/gcc (its uClinux target took the 68000
# for a CPU that reads words at odd addresses: programs died of address
# errors). Only the compiler proper, cc1, is replaced, in this volume's copy.
set -e
. /nugget/x68000/env.sh
H=$W/buildroot-out/host V=15.3.0
CC1=$(${CROSS}gcc.br_real -print-prog-name=cc1)
[ -f $CC1.orig ] && { echo "done already"; exit 0; }
cd $W
[ -f gcc-$V.tar.xz ] || curl -fsSL --retry 3 -o gcc-$V.tar.xz https://ftp.gnu.org/gnu/gcc/gcc-$V/gcc-$V.tar.xz
rm -rf gcc-$V gcc-build && tar xf gcc-$V.tar.xz
for p in /nugget/docker/patches/gcc/*/*.patch; do patch -d gcc-$V -p1 < $p; done
mkdir gcc-build && cd gcc-build
export LDFLAGS="-Wl,-rpath,$H/lib"
eval "../gcc-$V/configure $(${CROSS}gcc.br_real -v 2>&1 | sed -n 's/^Configured with: [^ ]* //p') --enable-languages=c --disable-bootstrap" > configure.log 2>&1
make -j10 all-gcc MAKEINFO=true > make.log 2>&1 || { grep -E 'error|Error' make.log | head; exit 1; }
cp -p $CC1 $CC1.orig && cp gcc/cc1 $CC1
echo "cc1 replaced"
