#!/bin/bash
# In the nugget-x68000-nugdesk container: BusyBox, nuginit, NugDesk, the HFS tools
# -- upstream's 68000 programs (bFLT), -DX68000 -- staged in /work/rootfs
# and packed as the kernel's initramfs; and the apps and games, in
# /work/apps (make-disks.sh puts them on the HFS disk).
set -e
. /nugget/x68000/env.sh
# the sources, laid out as upstream's build has them (src/linux: the Mac
# kernel's cursor header, for the types only)
rm -rf $T && mkdir -p $T/src/linux/arch/m68k/include/asm
cp -a /nugget/userland /nugget/desktop /nugget/hfs $T/
ln -s $W/microwindows $T/desktop/microwindows
ln -s $W/linux-7.3.4/lib $T/src/linux/lib
python3 - /nugget/patches/linux-7.3.5-macplus.patch $T/src/linux/arch/m68k/include/asm/macplus_cursor.h <<'PY'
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
R=$W/rootfs; U=$T/userland
rm -rf $R && mkdir -p $R/{bin,sbin,etc,proc,dev,root,tmp,sys}

# BusyBox
B=$W/busybox/busybox-1.36.1
cat $U/busybox-nommu-base.config $U/macplus.frag $X/configs/busybox.frag > /tmp/bb.frags
if ! cmp -s /tmp/bb.frags $W/busybox/frags || [ ! -f $B/busybox ]; then
  rm -rf $W/busybox && mkdir -p $W/busybox && tar xf $W/busybox-1.36.1.tar.bz2 -C $W/busybox
  (cd $B && patch -s -p1 < $U/busybox-ls.patch && patch -s -p1 < $U/busybox-mount-nonfs.patch
   $W/linux-7.3.4/scripts/kconfig/merge_config.sh -m -Q -O . $U/busybox-nommu-base.config $U/macplus.frag $X/configs/busybox.frag >/dev/null
   sed -i "s|^CONFIG_SYSROOT=.*|CONFIG_SYSROOT=\"$W/sysroot-bb\"|" .config
   yes "" | make ARCH=m68k CROSS_COMPILE=$CROSS oldconfig >/dev/null
   make ARCH=m68k CROSS_COMPILE=$CROSS -j8 busybox_unstripped busybox.links > make.log 2>&1 || { tail -30 make.log; exit 1; }
   cp busybox_unstripped busybox)
  cp /tmp/bb.frags $W/busybox/frags
fi
file $B/busybox | grep -q BFLT || { file $B/busybox; echo "BusyBox: not bFLT"; exit 1; }
odd_check $B/busybox_unstripped.gdb
$FLTHDR -s 16384 $B/busybox >/dev/null
cp $B/busybox $R/bin/busybox
while read -r p; do
  case "$p" in ""|/bin/busybox) continue;; esac
  mkdir -p "$R${p%/*}"; ln -sf /bin/busybox "$R$p"
done < $B/busybox.links
rm -f $R/sbin/init $R/linuxrc

prog() {	# out stack sources...
  local o=$1 s=$2; shift 2
  ${CROSS}gcc $UFLAGS -DX68000 $XF -o $o "$@" && odd_check $o.gdb && rm -f $o.gdb && $FLTHDR -s $s $o >/dev/null
}
prog $R/sbin/init 4096 $U/nuginit.c
prog $R/bin/askfirst 2048 $U/askfirst.c
prog $R/bin/fetch 4096 $U/fetch.c
prog $R/bin/kmctl 4096 $X/tools/kmctl.c
XF="-DMACPLUS -I$F -I$T/desktop -I$T/src/linux/arch/m68k/include" \
  prog $R/bin/nugdesk 16384 $U/nugdesk.c $U/str68000.S $U/draw68000.S
ln -sf nugdesk $R/bin/desktop
mkdir -p $R/apps
for a in Eyes FloppySaver NugEdit NugMon NugTerm; do ln -sf /bin/nugdesk $R/apps/$a; done

# the HFS tools and NugDesk's helper, hfsd (hfs/build-hfs.sh's)
H=$W/hfsutils
rm -rf $H && mkdir $H && tar xf $W/hfsutils.tar.gz -C $H --strip-components=1
(cd $H && patch -s -p1 < $T/hfs/hfsutils.patch && cp $T/hfs/{floppysaver.c,fsave.c,fsave.h,hfsd.c} .
 export CC=${CROSS}gcc AR=${CROSS}ar RANLIB=${CROSS}ranlib
 export CFLAGS="${UFLAGS%% -Wl,*} -DNUGGET=1 -std=gnu89 -Wno-implicit-int -Wno-implicit-function-declaration" LDFLAGS="$UFLAGS"
 ./configure --host=m68k-linux --build=x86_64-linux --without-tcl --without-tk >/dev/null
 make -s hfsutil CLIOBJS="hattrib.o hcd.o hcopy.o hdel.o hformat.o hls.o hmkdir.o hmount.o hpwd.o hrename.o hrmdir.o humount.o hvol.o floppysaver.o fsave.o hfsd.o" > make.log 2>&1 || { tail -30 make.log; exit 1; })
odd_check $H/hfsutil.gdb
$FLTHDR -s 16384 $H/hfsutil >/dev/null
install -m 755 $H/hfsutil $R/bin/hfsutil
for t in hattrib hcd hcopy hdel hdir hformat hls hmkdir hmount hpwd hrename hrmdir humount hvol floppysaver hfsd; do ln -sf hfsutil $R/bin/$t; done

{ printf '\033[H\033[2J'; awk '{ sub(/[ \t]+$/, ""); print }' /nugget/asciilogo.txt; echo; } > $R/etc/banner
cat > $R/etc/rc <<'RC'
# the Mac (HFS) disk, SCSI ID 1, by the name NugDesk and hfsd look for
[ -b /dev/sdb ] && ln -s sdb /dev/hd0
cat /etc/banner
# (MemTotal is what the kernel left for programs: 12 MB is its CONFIG_RAMSIZE)
sed -n '1{s/[^0-9]//g;h;};3{s/[^0-9]//g;H;g;s/\(.*\)\n\(.*\)/Memory: 12 MB, \1 KB for programs, \2 KB free/p;}' /proc/meminfo
echo 'Nugget Linux on the X68000. Command = CTRL, Option = OPT.2.'
echo 'nugdesk: the desktop (Option-N a terminal, Option-Q quits).'
RC
cat > $R/etc/profile <<'PRO'
export HOME=/root
export PATH=/bin:/sbin:/usr/bin
export PS1='x68000:\w# '
PRO
echo desktop > $R/etc/disk2
printf 'root:x:0:0:root:/root:/bin/sh\n' > $R/etc/passwd
mknod -m 600 $R/dev/console c 5 1
(cd $R && find . | LC_ALL=C sort | cpio -o -H newc --quiet) > $W/rootfs.cpio
echo "root: $(du -sk $R | cut -f1) KB"

# the apps and games: make-floppy.sh's list
A=$W/apps N=$U/nugapp
rm -rf $A && mkdir -p $A/Applications $A/Games
app() {	# out stack flags sources...
  local o=$1 s=$2 f=$3; shift 3
  ${CROSS}gcc $UFLAGS -DX68000 -I$N -I$F $f -o "$o" "$@" $N/nugapp.c $U/str68000.S || return 1
  # (Super Action Guy and Time Guy 3D: pointers left odd on purpose, their
  # displacements odd too, so that the two are even together)
  case "$o" in *"/Super Action Guy"|*"/Time Guy 3D") ;; *)
    odd_check "$o.gdb" || { echo "$o: odd addresses (above): left out" >&2; rm -f "$o" "$o.gdb"; return 0; } ;;
  esac
  # (a GOT slot read in part: gcc's bug, build-app.sh's check)
  if ${CROSS}objdump -d "$o.gdb" | awk '/^[0-9a-f]+ </ { s = $2 ~ /^<\.L/ } !s' |
     grep -E '\s[a-z]+[wb]\s+%a5@\([0-9]*\)' | grep -vE '%a5@\([0-9]*\)@' |
     awk '{ if (match($0, /%a5@\([0-9]+\)/) && substr($0, RSTART + 5, RLENGTH - 6) % 4 == 0) { print; f = 1 } } END { exit !f }'; then
    echo "$o: gcc used part of a GOT slot (above): left out" >&2; rm -f "$o" "$o.gdb"; return 0
  fi
  rm -f "$o.gdb"; $FLTHDR -s $s "$o" >/dev/null; printf 'NUGAPP1\n' >> "$o"
}
python3 $N/mknugedit.py $U/nugdesk.c /tmp/nugedit.c
app $A/Applications/Calculator 8192 "" $N/calculator.c &
app $A/Applications/Scribble 8192 "" $N/scribble.c &
app $A/Applications/NugEdit 8192 "" /tmp/nugedit.c &
app $A/Games/Bricks 8192 "" $N/bricks.c &
app $A/Games/Bubbles 8192 "" $N/bubbles.c &
app $A/Games/Facets 8192 "" $N/facets.c &
app $A/Games/Landmine 8192 "" $N/landmine.c &
app $A/Games/Doubles 8192 "" $N/doubles.c $N/rowblit.S &
wait
app $A/Games/Solitaire 8192 "" $N/solitaire.c $N/rowblit.S &
app $A/Games/LisaQuest 8192 "" $N/lisaquest.c &
app "$A/Games/Legend of Moof" 8192 "" $N/moof.c $N/moofblit.S &
app "$A/Games/Chuck-a Puck" 8192 "" $N/chuckapuck.c $N/puckspan.S &
app "$A/Games/Time Guy 3D" 8192 "" $N/raycast.c $N/rayfill.S &
app "$A/Games/Super Action Guy" 8192 "" $N/actionguy.c $N/agcopy.S &
app "$A/Games/GB Emu" 8192 "-O2 -DGB_JIT" $N/nuggb.c $N/gbcore.c $N/gbjit.c $N/gbjit_s.S $N/gbdraw.S &
wait
ls -l $A/Applications $A/Games
