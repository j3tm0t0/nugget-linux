#!/bin/bash
# In the nugget-x68030 container, after build-userland.sh: Nano-X and the
# desktop (desktop/), built for the 68030 (desktop/Makefile.nugget,
# TARGET=x68030), added to /work/rootfs. As desktop/build-desktop.sh, with
# libhfs (hfs/) for the file manager.
set -e
N=/nugget
R=/work/rootfs
export PATH=/work/musl/bin:$PATH
# libhfs: hfsutils 3.2.6 with Nugget's changes (hfs/hfsutils.patch)
H=/work/hfsutils
if [ ! -f $H/libhfs/libhfs.a ] || ! sha256sum -c --quiet --status $H/nugget.stamp 2>/dev/null; then
  T=/work/hfsutils_3.2.6.orig.tar.gz
  [ -f $T ] || curl -fsSL --retry 3 -o $T http://deb.debian.org/debian/pool/main/h/hfsutils/hfsutils_3.2.6.orig.tar.gz
  echo "bc9d22d6d252b920ec9cdf18e00b7655a6189b3f34f42e58d5bb152957289840  $T" | sha256sum -c --quiet -
  rm -rf $H && mkdir -p $H && tar xf $T -C $H --strip-components=1
  (cd $H && patch -s -p1 < $N/hfs/hfsutils.patch)
  (cd $H/libhfs && CC=m68k-musl-gcc AR=m68k-musl-ar RANLIB=m68k-musl-ranlib \
     CFLAGS="-Os -m68030 -ffunction-sections -fdata-sections -DNUGGET=1 -std=gnu89 -Wno-implicit-int -Wno-implicit-function-declaration" \
     ./configure --host=m68k-linux --build=x86_64-linux >/dev/null && make -s libhfs.a)
  sha256sum $N/hfs/hfsutils.patch > $H/nugget.stamp
fi
S=/work/nanox
rm -rf $S && mkdir -p $S && cp -a /work/microwindows/src/. $S/
cp $N/desktop/Makefile.nugget $N/desktop/m68kmem.S $S/
cp $N/desktop/{nxfiles,nxdoubles,nugedit,nugmon,eyes,nxapps,network,settings,about,nuginstall,wallpaper,fmclient}.c \
   $N/desktop/{fmclient,clip,cmdkey,romcursor,aboutlogo}.h $S/demos/nanox/
cp $N/hfs/fsave.c $N/hfs/fsave.h $N/hfs/floppysaver.c $S/demos/nanox/
cp $N/desktop/mwconfig.nugget $S/include/
# the Mac kernel's cursor header (engine/devmouse.c: /dev/kcursor, which the
# X68030's kernel hasn't, so the server draws its own cursor)
python3 - $N/patches/linux-7.3.5-macplus.patch $S/include/macplus_cursor.h <<'PY'
import sys
lines, out, on = open(sys.argv[1]).read().split('\n'), [], False
for l in lines:
    if l.startswith('diff --git'):
        on = l.endswith('b/arch/m68k/include/asm/macplus_cursor.h')
    elif on and l.startswith('+') and not l.startswith('+++'):
        out.append(l[1:])
open(sys.argv[2], 'w').write('\n'.join(out) + '\n')
PY
MULTI="eyes nxcalc nugedit nxterm nxdoubles nugmon network settings about nuginstall wallpaper nxmine"
make -s -C $S -f Makefile.nugget -j8 TARGET=x68030 HFS=$H/libhfs MULTI="$MULTI" 2>&1 | grep -E "error|undefined" || true
for b in nano-X nxapps nxfiles; do install -m 755 $S/bin/$b $R/bin/; done
m68k-musl-strip $R/bin/nano-X $R/bin/nxapps $R/bin/nxfiles
for a in $MULTI; do ln -sf nxapps $R/bin/$a; done
ln -sf nxapps $R/bin/xeyes
install -m 755 $N/desktop/desktop $R/bin/desktop
install -m 755 $N/desktop/quitdesktop $R/bin/quitdesktop
ln -sf nxfiles $R/bin/FloppySaver
mkdir -p $R/apps
for a in "Terminal:nxterm" "Eyes:eyes" "Calculator:nxcalc" "Landmine:nxmine" \
         "NugEdit:nugedit" "NugMon:nugmon" "Doubles:nxdoubles" "Quit Desktop:quitdesktop"; do
  ln -sf "/bin/${a#*:}" "$R/apps/${a%%:*}"
done
echo desktop > $R/etc/disk2
ls -l $R/bin/nano-X $R/bin/nxapps $R/bin/nxfiles | awk '{print $9, $5}'
