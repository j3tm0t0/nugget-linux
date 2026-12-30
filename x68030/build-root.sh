#!/bin/bash
# In the nugget-x68k-nugdesk container: the root filesystem in /work/rootfs
# -- BusyBox, NugDesk, its apps and hfsutils, as mac030/make-mac030.sh makes
# them for the 68030 Macs (-DSE30, glibc: the same sources, unchanged), and
# our own start (rootfs/). BB=1: BusyBox again. Then make-disks.sh.
set -e
X=/nugget/x68030 W=/work R=/work/rootfs C=m68k-linux-gnu-
$X/setup-build.sh
B=$W/busybox-1.36.1
if [ ! -f $B/busybox ] || [ -n "$BB" ]; then
  rm -rf $B && tar xf $W/busybox-1.36.1.tar.bz2 -C $W
  cd $B
  patch -s -p1 < /userland/busybox-ls.patch
  patch -s -p1 < /userland/busybox-mount-nonfs.patch
  /src/linux/scripts/kconfig/merge_config.sh -m -Q -O . /userland/busybox-nommu-base.config \
    /userland/macplus-net.frag /mac030/busybox.frag $X/configs/busybox.frag >/dev/null
  yes "" | make ARCH=m68k CROSS_COMPILE=$C oldconfig >/dev/null
  make ARCH=m68k CROSS_COMPILE=$C -j8 busybox busybox.links > make.log 2>&1 || { tail -20 make.log; exit 1; }
fi
rm -rf $R && mkdir -p $R/{bin,sbin,usr/bin,usr/sbin,lib,dev,proc,sys,tmp,root,mnt,apps,hd/Applications,hd/Games,hd/NugPrefs}
cp -a /mac030/rootfs/. $R/
cp -a $X/rootfs/. $R/
cp $B/busybox $R/bin/busybox && ${C}strip $R/bin/busybox
while read -r p; do
  case "$p" in ""|/bin/busybox) continue;; esac
  mkdir -p "$R${p%/*}"; ln -sf /bin/busybox "$R$p"
done < $B/busybox.links
ln -sfn /tmp/resolv.conf $R/etc/resolv.conf
cp -a /usr/m68k-linux-gnu/lib/{ld.so.1,libc.so.6,libm.so.6,libgcc_s.so.2} $R/lib/
CF="-Os -m68020-40"
one() { local o=$1; shift; ${C}gcc $CF "$@" -o $R/bin/$o && ${C}strip $R/bin/$o; }
one fetch -DSE30 /userland/fetch.c
one sntp /userland/sntp.c
for t in evdump fptest swaptest fbtest; do one $t $X/tools/$t.c; done
install -m 755 $X/tools/pstat /userland/eth-up $R/bin/
F=/tmp/inc; mkdir -p $F/asm && sh /userland/nugdesk-fonts.sh $F >/dev/null
cp /src/linux/arch/m68k/include/asm/macplus_cursor.h $F/asm/
cp /src/linux/arch/m68k/include/asm/macplus_cursor.h /userland/nugapp/
${C}gcc -static $CF -DMACPLUS -DSE30 '-DMACHINE="X68030"' -DSH_MAX=848 -I$F -I/desktop -o $W/out/nugdesk.elf /userland/nugdesk.c /userland/draw68000.S &
nd=$!
${C}gcc -static $CF -DMACPLUS -DSE30 -DCOLOR8 '-DMACHINE="X68030"' -DSH_MAX=848 -I$F -I/desktop -o $W/out/nugdesk8.elf /userland/nugdesk.c /userland/draw68000.S &
nd8=$!
H=$W/hfsutils
rm -rf $H && mkdir $H && tar xf $W/hfsutils_3.2.6.orig.tar.gz -C $H --strip-components=1
(cd $H && patch -s -p1 < /hfs/hfsutils.patch && cp /hfs/{floppysaver.c,fsave.c,fsave.h,hfsd.c} . &&
 CC=${C}gcc AR=${C}ar RANLIB=${C}ranlib \
 CFLAGS="$CF -DNUGGET=1 -DSE30 -std=gnu89 -Wno-implicit-int -Wno-implicit-function-declaration" \
 ./configure --host=m68k-linux --build=x86_64-linux --without-tcl --without-tk >/dev/null &&
 make -s hfsutil CLIOBJS="hattrib.o hcd.o hcopy.o hdel.o hformat.o hls.o hmkdir.o hmount.o hpwd.o hrename.o hrmdir.o humount.o hvol.o floppysaver.o fsave.o hfsd.o" \
 > make.log 2>&1 || { tail -30 make.log; exit 1; })
${C}strip -o $R/bin/hfsutil $H/hfsutil
for t in hattrib hcd hcopy hdel hdir hformat hls hmkdir hmount hpwd hrename hrmdir humount hvol floppysaver hfsd; do
  ln -sf hfsutil $R/bin/$t
done
# the apps: in /apps (the Apps menu), and Nugget HD's folders by links
P=/userland/nugapp
app() {	# folder name flags sources...
  local d=$1 n=$2 f=$3; shift 3
  CFLAGS="-I$F $f" bash /mac030/build-app-030.sh "$R/apps/$n" "$@" > "/tmp/app-$n.log" 2>&1 &&
    ln -sf "/apps/$n" "$R/hd/$d/$n" || { echo "NOT BUILT: $n"; tail -5 "/tmp/app-$n.log"; rm -f "$R/apps/$n"; }
}
app Applications Calculator "" $P/calculator.c &
app Applications NugIRC "" $P/nugirc.c &
app Applications NugMUD "" $P/nugmud.c &
app Applications Scribble "" $P/scribble.c &
app Games Bricks "" $P/bricks.c &
app Games Bubbles "" $P/bubbles.c &
app Games Facets "" $P/facets.c &
app Games Landmine "" $P/landmine.c &
wait $!
app Games Doubles "" $P/doubles.c $P/rowblit.S &
app Games Solitaire "" $P/solitaire.c $P/rowblit.S &
app Games LisaQuest "" $P/lisaquest.c &
app Games "Legend of Moof" "" $P/moof.c $P/moofblit.S &
app Games "Chuck-a Puck" "" $P/chuckapuck.c $P/puckspan.S &
app Games "Time Guy 3D" "" $P/raycast.c $P/rayfill.S &
app Games "Super Action Guy" "" $P/actionguy.c $P/agcopy.S &
app Games "GB Emu" "-O2 -DGB_JIT" $P/nuggb.c $P/gbcore.c $P/gbjit.c $P/gbjit_s.S $P/gbdraw.S &
wait $nd || { echo "NOT BUILT: nugdesk"; exit 1; }
wait $nd8 || { echo "NOT BUILT: nugdesk8"; exit 1; }
wait
${C}strip -o $R/bin/nugdesk $W/out/nugdesk.elf
${C}strip -o $R/bin/nugdesk8 $W/out/nugdesk8.elf
ln -sf nugdesk $R/bin/desktop
for a in Eyes NugMon NugTerm; do ln -sf /bin/nugdesk $R/apps/$a; done
ls $R/apps | tr '\n' ' '; echo
echo "root: $(du -sk $R | cut -f1) KB"
