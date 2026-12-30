# in the nugget-x68000-nugdesk container: the paths and flags the build scripts share
export X=/nugget/x68000 W=/work T=/work/tree
export PATH=/work/buildroot-out/host/bin:$PATH
export CROSS=m68k-buildroot-uclinux-uclibc-
export FLTHDR=${CROSS}flthdr
# (-fno-store-merging: gcc joins stores into words at odd addresses else,
# as linux-pro68k found)
export UFLAGS="--sysroot=$W/sysroot-bb -Os -m68000 -msep-data -fno-common -fno-store-merging -ffunction-sections -fdata-sections -Wl,--gc-sections -Wl,-elf2flt -Wl,-move-rodata -Wl,-u,__mulsi3,-u,__divsi3,-u,__udivsi3,-u,__modsi3,-u,__umodsi3"
# word or long accesses at an odd displacement in a program's code (its .gdb
# ELF): an address error on the 68000. Prints them; true if there are none.
odd_check() {
  ! ${CROSS}objdump -d "$1" | awk -v n="$1" '/^[0-9a-f]+ </ { f = $2; next }
    /\t(move|clr|or|and|add|sub|cmp|tst|eor|not|neg)[a-z]*[wl] / && /@\(-?[0-9]*[13579]\)/ && f !~ /<\.L/ { print n ": " f, $0 }' | grep .
}
