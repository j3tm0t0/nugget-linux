#!/bin/bash
# In the nugget-x68030 container, once: the sources in /work and musl for
# the 68030 in /work/musl (m68k-musl-gcc: Debian's m68k-linux-gnu-gcc with
# musl's specs), with the kernel's headers. Again after a merge that changed
# desktop/microwindows.patch: it's put on afresh.
set -e
cd /work
get() { [ -f "$2" ] || curl -fsSL --retry 3 -o "$2" "$1"; echo "$3  $2" | sha256sum -c --quiet -; }
get https://cdn.kernel.org/pub/linux/kernel/v7.x/linux-7.3.4.tar.xz linux-7.3.4.tar.xz b11b6df8295e8e991ff040b71aaa4994a8b55caa23b6b092907f195b5840fd1f
get https://musl.libc.org/releases/musl-1.2.5.tar.gz musl-1.2.5.tar.gz a9a118bbe84d8764da0ea0d28b3ab3fae8477fc7e4085d90102b8596fc7c75e4
get https://busybox.net/downloads/busybox-1.36.1.tar.bz2 busybox-1.36.1.tar.bz2 b8cc24c9574d809e7279c3be349795c5d5ceb6fdf19ca709f80cde50e47de314
[ -d linux-7.3.4 ] || tar xf linux-7.3.4.tar.xz
if [ ! -d microwindows ]; then
  git clone -q https://github.com/ghaerr/microwindows.git
fi
P=/nugget/desktop/microwindows.patch
if ! sha256sum -c --quiet --status microwindows.stamp 2>/dev/null; then
  git -C microwindows checkout -qf 3b20527
  git -C microwindows clean -qfdx
  git -C microwindows apply $P
  sha256sum $P > microwindows.stamp
fi
if [ ! -x musl/bin/m68k-musl-gcc ]; then
  rm -rf musl-1.2.5 && tar xf musl-1.2.5.tar.gz && cd musl-1.2.5
  ./configure --target=m68k-linux-gnu CROSS_COMPILE=m68k-linux-gnu- CFLAGS="-Os -m68030" \
    --prefix=/work/musl --disable-shared >/dev/null
  make -s -j8
  make -s install
  sh tools/musl-gcc.specs.sh /work/musl/include /work/musl/lib /lib/ld-musl-m68k.so.1 > /work/musl/lib/musl-gcc.specs
  mkdir -p /work/musl/bin
  printf '#!/bin/sh\nexec m68k-linux-gnu-gcc -m68030 "$@" -specs /work/musl/lib/musl-gcc.specs\n' > /work/musl/bin/m68k-musl-gcc
  chmod +x /work/musl/bin/m68k-musl-gcc
  for t in ar nm strip objcopy ranlib size objdump ld as readelf; do
    ln -sf /usr/bin/m68k-linux-gnu-$t /work/musl/bin/m68k-musl-$t
  done
  cd /work
fi
# the kernel's headers (linux/fb.h, input.h ...), built outside the tree
make -s -C linux-7.3.4 O=/work/hdrbuild ARCH=m68k headers_install INSTALL_HDR_PATH=/work/musl
