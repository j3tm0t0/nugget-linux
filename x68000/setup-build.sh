#!/bin/bash
# In the nugget-x68000-nugdesk container, once: the C library without threads
# (docker/build-uclibc.sh's; its data apart from its code, -msep-data,
# as the programs'), and the kernel tree with linux-pro68k's
# patches. The toolchain (/work/buildroot-out/host) is linux-pro68k's:
# copied from its volume, at the same path (README.md).
set -e
. /nugget/x68000/env.sh
cd $W
if [ ! -f linux-7.3.4/arch/m68k/68000/x68k.c ]; then
  python3 /pro68k/scripts/patch-kernel.py $W/linux-7.3.4
fi
if [ ! -d sysroot-bb ]; then
  mkdir -p ~/src && cp uClibc-ng-1.0.54.tar.xz ~/src/
  sed -e "s/^CROSS=.*/CROSS=$CROSS/" -e "s|^W=.*|W=$W|" \
    -e '/^UCLIBC_HAS_STDIO_BUFSIZ_512=y/a # UCLIBC_FORMAT_FLAT is not set\nUCLIBC_FORMAT_FLAT_SEP_DATA=y\nUCLIBC_EXTRA_CFLAGS="-fno-store-merging"' \
    /nugget/docker/build-uclibc.sh > /tmp/build-uclibc.sh
  bash /tmp/build-uclibc.sh
fi
