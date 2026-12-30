#!/bin/bash
# In the nugget-x68k-nugdesk container: the sources in /work, and
# /work/tree with this repository's parts laid out as upstream's scripts
# have them (/userland, /desktop, /hfs, /src/linux). Run again after
# changing userland/, desktop/ or hfs/ (build-root.sh does).
set -e
N=/nugget W=/work T=/work/tree
cd $W
get() { [ -f "$2" ] || curl -fsSL --retry 3 -o "$2" "$1"; echo "$3  $2" | sha256sum -c --quiet -; }
get https://cdn.kernel.org/pub/linux/kernel/v7.x/linux-7.3.4.tar.xz linux-7.3.4.tar.xz b11b6df8295e8e991ff040b71aaa4994a8b55caa23b6b092907f195b5840fd1f
get https://busybox.net/downloads/busybox-1.36.1.tar.bz2 busybox-1.36.1.tar.bz2 b8cc24c9574d809e7279c3be349795c5d5ceb6fdf19ca709f80cde50e47de314
get http://deb.debian.org/debian/pool/main/h/hfsutils/hfsutils_3.2.6.orig.tar.gz hfsutils_3.2.6.orig.tar.gz bc9d22d6d252b920ec9cdf18e00b7655a6189b3f34f42e58d5bb152957289840
[ -d linux-7.3.4 ] || tar xf linux-7.3.4.tar.xz
[ -d microwindows ] || git clone -q https://github.com/ghaerr/microwindows.git
P=$N/desktop/microwindows.patch
if ! sha256sum -c --quiet --status microwindows.stamp 2>/dev/null; then
  git -C microwindows checkout -qf 3b20527
  git -C microwindows clean -qfdx
  git -C microwindows apply $P
  sha256sum $P > microwindows.stamp
fi
mkdir -p $T
rsync -a --delete --exclude /desktop/microwindows $N/userland $N/desktop $N/hfs $N/mac030 $T/
ln -sfn $W/microwindows $T/desktop/microwindows
mkdir -p /src && ln -sfn $W/linux-7.3.4 /src/linux
for d in userland desktop hfs mac030; do ln -sfn $T/$d /$d; done
# the apps' icons, afresh (mkwmicons.py writes them into microwindows)
python3 $T/desktop/mkwmicons.py >/dev/null
