#!/bin/bash
# In the nugget-x68030 container, after build-userland.sh (and
# build-desktop.sh, if the Nano-X desktop's wanted too): NugDesk
# (userland/nugdesk.c), the HFS tools and its helper hfsd, in /work/rootfs;
# and the apps and games, in /work/apps, for the HFS disk (make-hfs.sh).
# Static ELF against musl, as the rest here; x68000/build-userland.sh is
# the 68000's.
set -e
N=/nugget W=/work T=/work/ndtree R=/work/rootfs
export PATH=$W/musl/bin:$PATH
CC=m68k-musl-gcc
# (-fno-strict-aliasing: written for uClibc's gcc flags, much casting)
CF="-static -Os -fno-common -fno-strict-aliasing -ffunction-sections -fdata-sections -Wl,--gc-sections -DX68000 -DX68030"
rm -rf $T && mkdir -p $T/src/linux/arch/m68k/include/asm
cp -a $N/userland $N/desktop $N/hfs $T/
ln -s $W/microwindows $T/desktop/microwindows
ln -s $W/linux-7.3.4/lib $T/src/linux/lib
# (the Mac kernel's cursor header, for its types)
python3 - $N/patches/linux-7.3.5-macplus.patch $T/src/linux/arch/m68k/include/asm/macplus_cursor.h <<'PY'
import sys
out, on = [], False
for l in open(sys.argv[1]).read().split('\n'):
    if l.startswith('diff --git'):
        on = l.endswith('b/arch/m68k/include/asm/macplus_cursor.h')
    elif on and l.startswith('+') and not l.startswith('+++'):
        out.append(l[1:])
assert out
open(sys.argv[2], 'w').write('\n'.join(out) + '\n')
PY
rm -rf /src /desktop && ln -s $T/src /src && ln -s $T/desktop /desktop	# (nugdesk-fonts.sh's paths)
F=$W/fonts; mkdir -p $F && sh $T/userland/nugdesk-fonts.sh $F
U=$T/userland P=$T/userland/nugapp
$CC $CF -DMACPLUS -I$F -I$T/desktop -I$T/src/linux/arch/m68k/include -o $R/bin/nugdesk $U/nugdesk.c $U/draw68000.S
m68k-musl-strip $R/bin/nugdesk

H=$W/hfsutils-nd
rm -rf $H && mkdir $H && tar xf $W/hfsutils_3.2.6.orig.tar.gz -C $H --strip-components=1
(cd $H && patch -s -p1 < $T/hfs/hfsutils.patch && cp $T/hfs/{floppysaver.c,fsave.c,fsave.h,hfsd.c} .
 export CC AR=m68k-musl-ar RANLIB=m68k-musl-ranlib
 export CFLAGS="${CF/ -Wl,--gc-sections/} -DNUGGET=1 -std=gnu89 -Wno-implicit-int -Wno-implicit-function-declaration" LDFLAGS="-static -Wl,--gc-sections"
 ./configure --host=m68k-linux --build=x86_64-linux --without-tcl --without-tk >/dev/null
 make -s hfsutil CLIOBJS="hattrib.o hcd.o hcopy.o hdel.o hformat.o hls.o hmkdir.o hmount.o hpwd.o hrename.o hrmdir.o humount.o hvol.o floppysaver.o fsave.o hfsd.o" > make.log 2>&1 || { tail -30 make.log; exit 1; })
m68k-musl-strip -o $R/bin/hfsutil $H/hfsutil
for t in hattrib hcd hcopy hdel hdir hformat hls hmkdir hmount hpwd hrename hrmdir humount hvol hfsd; do ln -sf hfsutil $R/bin/$t; done

A=$W/apps
rm -rf $A && mkdir -p $A/Applications $A/Games
app() {	# out flags sources...
  local o=$1 f=$2; shift 2
  $CC $CF -I$P -I$F $f -o "$o" "$@" $P/nugapp.c && m68k-musl-strip "$o" && printf 'NUGAPP1\n' >> "$o" ||
    { echo "$o: not built" >&2; rm -f "$o"; }
}
python3 $P/mknugedit.py $U/nugdesk.c /tmp/nugedit.c
app $A/Applications/Calculator "" $P/calculator.c &
app $A/Applications/Scribble "" $P/scribble.c &
app $A/Applications/NugEdit "" /tmp/nugedit.c &
app $A/Games/Bricks "" $P/bricks.c &
app $A/Games/Bubbles "" $P/bubbles.c &
app $A/Games/Facets "" $P/facets.c &
app $A/Games/Landmine "" $P/landmine.c &
app $A/Games/Doubles "" $P/doubles.c $P/rowblit.S &
wait
app $A/Games/Solitaire "" $P/solitaire.c $P/rowblit.S &
app $A/Games/LisaQuest "" $P/lisaquest.c &
app "$A/Games/Chuck-a Puck" "" $P/chuckapuck.c $P/puckspan.S &
app "$A/Games/Time Guy 3D" "" $P/raycast.c $P/rayfill.S &
wait
# (not GB Emu: it's made around its translator, whose 68000 code would need
# the 68030's instruction cache flushed. Nor Legend of Moof and Super Action
# Guy: the whole screen, which no app gets here)
ls -l $R/bin/nugdesk $R/bin/hfsutil $A/Applications $A/Games | awk 'NF > 5 { $1 = $2 = $3 = $4 = $6 = $7 = $8 = ""; print }'
echo "root: $(du -sk $R | cut -f1) KB, apps: $(du -sk $A | cut -f1) KB"
