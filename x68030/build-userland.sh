#!/bin/bash
# In the nugget-x68030 container: BusyBox (static, musl) and the root
# filesystem staged in /work/rootfs. Then build-desktop.sh adds Nano-X.
set -e
X=/nugget/x68030
U=/nugget/userland
BB_VER=1.36.1
export PATH=/work/musl/bin:$PATH
W=/work
cd $W && rm -rf busybox && mkdir busybox && cd busybox
tar xf $W/busybox-$BB_VER.tar.bz2 && cd busybox-$BB_VER
patch -s -p1 < $U/busybox-ls.patch
$W/linux-7.3.4/scripts/kconfig/merge_config.sh -m -Q -O . \
  $U/busybox-nommu-base.config $U/macplus.frag $X/configs/busybox.frag >/dev/null
yes "" | make oldconfig >/dev/null
make -j8 busybox busybox.links 2>&1 | grep -E "error|Error" || true
ls -l busybox
R=$W/rootfs
rm -rf $R && mkdir -p $R/{bin,sbin,etc,proc,sys,dev,root,tmp,var,usr/bin}
cp busybox $R/bin/busybox
while read -r p; do
  case "$p" in ""|/bin/busybox) continue;; esac
  mkdir -p "$R${p%/*}"; ln -sf /bin/busybox "$R$p"
done < busybox.links
ln -sf /bin/busybox $R/sbin/init
m68k-musl-gcc -static -Os -o $R/bin/evdump $X/tools/evdump.c
m68k-musl-gcc -static -Os -o $R/bin/fptest $X/tools/fptest.c
m68k-musl-gcc -static -Os -o $R/bin/swaptest $X/tools/swaptest.c
install -m 755 $X/tools/pstat $R/bin/pstat
m68k-musl-gcc -static -Os -o $R/bin/fbtest $X/tools/fbtest.c
{ printf '\033[H\033[2J'; awk '{ sub(/[ \t]+$/, ""); print }' /nugget/asciilogo.txt; echo; } > $R/etc/banner
# The root is mounted read-only (as the Plus's ROMfs): /tmp is ramfs,
# swap is its own disk, and the Mac (HFS) one ID 3 (/dev/hd0, as the desktop
# looks for it). (remount,rw to change it: ID 1 is writable.)
cat > $R/etc/inittab <<'TAB'
::sysinit:/bin/dmesg -n 4
::sysinit:/bin/mount -t proc proc /proc
::sysinit:/bin/mount -t ramfs tmp /tmp
::sysinit:/bin/sh -c '[ -b /dev/sdc ] && swapon /dev/sdc'
::sysinit:/bin/sh -c '[ -b /dev/sdd ] && ln -s sdd /dev/hd0'
::sysinit:/bin/cat /etc/banner
::sysinit:/bin/echo 'Nugget Linux on the X68030.'
tty1::respawn:-/bin/sh
ttyX0::respawn:-/bin/sh
::shutdown:/bin/sync
::shutdown:/sbin/swapoff -a
::shutdown:/bin/mount -o remount,ro /
TAB
cat > $R/etc/profile <<'PRO'
export HOME=/root
export PATH=/bin:/sbin:/usr/bin
PRO
printf 'root:x:0:0:root:/root:/bin/sh\n' > $R/etc/passwd
printf 'root:x:0:\n' > $R/etc/group
echo "rootfs: $(du -sk $R | cut -f1) KB, $(wc -l < busybox.links) applets"
