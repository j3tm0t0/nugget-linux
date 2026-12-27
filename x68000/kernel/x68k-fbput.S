/* SPDX-License-Identifier: GPL-2.0 */
/*
 * void x68k_fbput(void *dst, const void *src, unsigned long longs,
 *		   unsigned long rows)
 * Rows of a picture laid out as the text VRAM is (128 bytes a row), longs
 * longs of each, both ends on a long. longs and rows at least 1.
 */
.text
.globl x68k_fbput
x68k_fbput:
	moveml	%d2-%d4/%a2,%sp@-
	movel	%sp@(20),%a0
	movel	%sp@(24),%a1
	movel	%sp@(28),%d2		/* longs */
	movel	%sp@(32),%d3		/* rows */
	moveq	#32,%d4
	subl	%d2,%d4
	addl	%d4,%d4
	addl	%d4,%d4			/* from a row's end to the next */
	/* into the unrolled 32 moves, 2 bytes each, so that longs are done */
	moveq	#32,%d1
	subl	%d2,%d1
	addl	%d1,%d1
	lea	%pc@(2f),%a2
	addal	%d1,%a2
	subql	#1,%d3
1:	jmp	%a2@
2:
	.rept	32
	movel	%a1@+,%a0@+
	.endr
	addal	%d4,%a0
	addal	%d4,%a1
	dbra	%d3,1b
	moveml	%sp@+,%d2-%d4/%a2
	rts
.section .note.GNU-stack,"",@progbits
