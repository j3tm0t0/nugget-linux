/* SPDX-License-Identifier: GPL-2.0 */
/* Loaded at 0x100000 by standalone IPL; linked for relocation to 0xb00000.
 * No firmware calls after entry. CPU-specific handover, MMU initially disabled.
 */
#ifndef TARGET_68030
#define TARGET_68030 0
#endif
/* Where the relocation stub runs, its stack and the RAM size for bootinfo.
 * The defaults are the 12 MiB layout; a smaller RAM (e.g. 4 MiB on a stock
 * X68030) passes all three from build-root-media.py --ram-mib. */
#ifndef STAGE2_BASE
#define STAGE2_BASE 0xb00000
#endif
#ifndef STAGE2_STACK
#define STAGE2_STACK 0xbf0000
#endif
/* BI_FPUTYPE for the 68030 profile: 0 (none), 1 (68881) or 2 (68882). */
#ifndef FPU_TYPE_030
#define FPU_TYPE_030 0
#endif
/* FPU_PROBE: stage2 finds out instead (the X68030's FPU is optional). */
#ifndef FPU_PROBE
#define FPU_PROBE 0
#endif
#ifndef RAM_BYTES
#define RAM_BYTES 0xc00000
#endif
#ifndef HAVE_INITRD
#define HAVE_INITRD 1
#endif
#ifndef KERNEL_IMAGE
#define KERNEL_IMAGE "/project/artifacts/linux-mmu-debian.bin"
#endif
#ifndef INITRD_IMAGE
#define INITRD_IMAGE "/project/artifacts/debian-stage1.cpio.gz"
#endif
#ifndef COMMAND_LINE
#define COMMAND_LINE "console=ttyX0,78125 loglevel=8 rdinit=/init"
#endif
#if TARGET_68030 && HAVE_INITRD
#error "68030 profile supports disk root without an initrd only"
#endif
.text
.globl _start
_start:
 movew #0x2700,%sr
 #if TARGET_68030
 /* 030 CACR clear-I/clear-D bits, cache enable bits remain zero. */
 movel #0x808,%d0
 movec %d0,%cacr
 #else
 cpusha %bc
 moveq #0,%d0
 movec %d0,%cacr
 #endif
 lea _start(%pc),%a0
 lea STAGE2_BASE,%a1
 movel #(relocated_end-_start)/4,%d0
1: movel %a0@+,%a1@+
 subql #1,%d0
 bne 1b
 movel #relocated,%a0
 jmp %a0@
relocated:
 lea STAGE2_STACK,%sp
 moveq #0,%d0
 movec %d0,%vbr
 #if TARGET_68030
 /* 030 uses PMOVE and TT0/TT1, not 040/060 MOVEC/ITT/DTT. */
 lea zero_control(%pc),%a0
 pmove %a0@,%tc
 pmove %a0@,%tt0
 pmove %a0@,%tt1
 #if FPU_PROBE
 /* Is there a 68881/68882? Without one, FNOP takes the line-F trap
  * (vector 11). With one, FSAVE's idle frame tells which: 0x18 bytes
  * on a 68881, 0x38 on a 68882. The answer goes in BI_FPUTYPE. */
 movel 0x2c,%d2
 movel #no_fpu,0x2c
 movel %sp,%d3
 fnop
 fsave %sp@-
 moveq #2,%d1
 cmpib #0x18,%sp@(1)
 bne 1f
 moveq #1,%d1
1: movel %d3,%sp
 movel %d1,bi_fputype
 bra fpu_probed
no_fpu:
 movel %d3,%sp
 clrl bi_fputype
fpu_probed:
 movel %d2,0x2c
 #endif
 #else
 movec %d0,%tc
 movec %d0,%itt0
 movec %d0,%itt1
 movec %d0,%dtt0
 movec %d0,%dtt1
 #endif
 #if HAVE_INITRD
 /* Save initrd first, before copying the overlapping kernel downwards. */
 lea 0x100000+(initrd_data-_start),%a0
 lea 0x14000000,%a1
 movel #(initrd_end-initrd_data+3)/4,%d0
2: movel %a0@+,%a1@+
 subql #1,%d0
 bne 2b
 #endif
 lea 0x100000+(kernel_data-_start),%a0
 lea 0x1000,%a1
 movel #(kernel_end-kernel_data+3)/4,%d0
3: movel %a0@+,%a1@+
 subql #1,%d0
 bne 3b
 /* Zero ELF BSS through _end, then append standard m68k bootinfo. */
 movel #KERNEL_END,%d0
 subl %a1,%d0
 lsrl #2,%d0
 beq 5f
4: clrl %a1@+
 subql #1,%d0
 bne 4b
5: lea bootinfo,%a0
 movel #(bootinfo_end-bootinfo)/4,%d0
6: movel %a0@+,%a1@+
 subql #1,%d0
 bne 6b
 lea message,%a0
7: moveb %a0@+,%d0
 beq 9f
8: btst #2,0xe98005
 beq 8b
 moveb %d0,0xe98007
 .rept 16
 nop
 .endr
 bra 7b
9: jmp 0x1000
.balign 4
bootinfo:
 .word 1,8
 .long 15
 .word 2,8
 #if TARGET_68030
 .long 2
 .word 3,8
bi_fputype:
 .long FPU_TYPE_030
 .word 4,8
 .long 2
 #else
 .long 8
 .word 3,8
 .long 8
 .word 4,8
 .long 8
 #endif
 .word 5,12
 .long 0,RAM_BYTES
 #if !TARGET_68030
 .word 5,12
 .long 0x10000000,0x08000000
 #endif
 #if HAVE_INITRD
 .word 6,12
 .long 0x14000000,initrd_end-initrd_data
 #endif
 .word 7,cmd_end-cmd+4
cmd: .asciz COMMAND_LINE
 .balign 4
cmd_end:
 .word 0,4
bootinfo_end:
#if HAVE_INITRD
message: .asciz "\r\nMMU media: relocated; Debian initrd ready; entering Linux\r\n"
#else
message: .asciz "\r\nMMU media: relocated; no initrd; entering Linux\r\n"
#endif
.balign 4
 #if TARGET_68030
zero_control: .long 0
 #endif
relocated_end:
kernel_data:
 .incbin KERNEL_IMAGE
kernel_end:
.balign 4
initrd_data:
 #if HAVE_INITRD
 .incbin INITRD_IMAGE
 #endif
initrd_end:
.balign 4
.section .note.GNU-stack,"",@progbits
