// SPDX-License-Identifier: GPL-2.0
/*
 * The X68000's graphics screen as an 8-bit framebuffer.
 *
 * Graphics VRAM is a word a pixel whatever the depth, so programs draw a
 * byte a pixel in memory (the shadow) and what changed is copied out: the
 * pages written to (deferred I/O), the console's rectangles, the pointer's.
 *
 *  x68k_video=8	512 x 512, 256 colors: the palette is the hardware's
 *  x68k_video=16c	768 x 512, 16 colors: each of the 256 is shown as the
 *			nearest two of a fixed 16, in a checkerboard
 */
#include <linux/console.h>
#include <linux/fb.h>
#include <linux/init.h>
#include <linux/io.h>
#include <linux/mm.h>
#include <linux/vmalloc.h>
#include <asm/cacheflush.h>
#include "x68k-nugget.h"

#define W(a) (*(volatile u16 *)(a))
#define CRTC(r) W(0xe80000 + 2 * (r))
#define GVRAM 0xc00000		/* not in the BSP's 1:1 I/O mapping */

static bool c16;
static unsigned int width;
static u8 *shadow;
static unsigned long gvram;
static u32 pseudo[16];
static u8 dither[2][256];

/* the 16: grays, then what a desktop's icons are made of */
static const u8 pal16[16][3] = {
	{0,0,0}, {255,255,255}, {51,51,51}, {102,102,102}, {153,153,153}, {204,204,204},
	{204,0,0}, {0,153,0}, {0,0,204}, {255,204,0}, {0,204,204}, {204,0,204},
	{255,128,0}, {128,64,0}, {102,153,255}, {0,0,102},
};

static u16 grbi(unsigned int r, unsigned int g, unsigned int b)
{
	return (g >> 3) << 11 | (r >> 3) << 6 | (b >> 3) << 1;
}

/* the rectangle's rows from the shadow to the screen */
static void copy_out(int x0, int y0, int x1, int y1)
{
	unsigned long flags;
	int x, y;

	x0 = max(x0, 0) & ~3;
	x1 = min(ALIGN(x1, 4), (int)width);
	y0 = max(y0, 0);
	y1 = min(y1, 512);
	for (y = y0; y < y1; y++) {
		const u32 *s = (const u32 *)(shadow + y * width + x0);
		volatile u16 *d = (volatile u16 *)(gvram + (y << (c16 ? 11 : 10)) + 2 * x0);
		const u8 *a = dither[y & 1], *b = dither[~y & 1];

		/* a row whole: the pointer is drawn from an interrupt */
		local_irq_save(flags);
		if (c16)
			for (x = x0; x < x1; x += 4, d += 4) {
				u32 v = *s++;

				d[0] = a[v >> 24];
				d[1] = b[v >> 16 & 255];
				d[2] = a[v >> 8 & 255];
				d[3] = b[v & 255];
			}
		else
			for (x = x0; x < x1; x += 4, d += 4) {
				u32 v = *s++;

				d[0] = v >> 24;	/* (the high byte isn't there) */
				d[1] = v >> 16;
				d[2] = v >> 8;
				d[3] = v;
			}
		local_irq_restore(flags);
	}
}

/* Programs write through an uncached mapping of their own; the 68030's
 * cache is by logical address, so drop the kernel's view before reading. */
void x68k_gvram_update(int x0, int y0, int x1, int y1)
{
	flush_cache_all();
	copy_out(x0, y0, x1, y1);
}

static void damage_area(struct fb_info *info, u32 x, u32 y, u32 w, u32 h)
{
	copy_out(x, y, x + w, y + h);
}

static void damage_range(struct fb_info *info, off_t off, size_t len)
{
	copy_out(0, off / width, width, DIV_ROUND_UP(off + len, width));
}

FB_GEN_DEFAULT_DEFERRED_SYSMEM_OPS(x68k_gv, damage_range, damage_area)

static void deferred_io(struct fb_info *info, struct list_head *pages)
{
	struct fb_deferred_io_pageref *p;
	int done = 0;

	flush_cache_all();
	list_for_each_entry(p, pages, list) {	/* (sorted: a row in two pages once) */
		int y0 = max_t(int, p->offset / width, done);
		int y1 = DIV_ROUND_UP(p->offset + PAGE_SIZE, width);

		copy_out(0, y0, width, y1);
		done = y1;
	}
}

static struct fb_deferred_io defio = {
	.delay = 1,
	.sort_pagereflist = true,
	.deferred_io = deferred_io,
};

/* the two of the 16 whose mean is nearest, and not too far apart */
static void pick(unsigned int reg, int r, int g, int b)
{
	int i, j, best = INT_MAX;

	for (i = 0; i < 16; i++)
		for (j = i; j < 16; j++) {
			const u8 *p = pal16[i], *q = pal16[j];
			int dr = p[0] + q[0] - 2 * r, dg = p[1] + q[1] - 2 * g, db = p[2] + q[2] - 2 * b;
			int er = p[0] - q[0], eg = p[1] - q[1], eb = p[2] - q[2];
			int e = 3 * dr * dr + 6 * dg * dg + db * db +
				(3 * er * er + 6 * eg * eg + eb * eb) / 4;

			if (e < best) {
				best = e;
				dither[0][reg] = i;
				dither[1][reg] = j;
			}
		}
}

static int setcolreg(unsigned int reg, unsigned int r, unsigned int g,
		     unsigned int b, unsigned int trans, struct fb_info *info)
{
	if (reg > 255)
		return 1;
	r >>= 8, g >>= 8, b >>= 8;
	if (reg < 16)
		pseudo[reg] = reg;
	if (c16)
		pick(reg, r, g, b);
	else
		W(0xe82000 + 2 * reg) = grbi(r, g, b);
	return 0;
}

static int setcmap(struct fb_cmap *cmap, struct fb_info *info)
{
	int i;

	for (i = 0; i < cmap->len; i++)
		if (setcolreg(cmap->start + i, cmap->red[i], cmap->green[i], cmap->blue[i], 0, info))
			return -EINVAL;
	if (c16)
		x68k_gvram_update(0, 0, width, 512);
	return 0;
}

static const struct fb_ops ops = {
	.owner = THIS_MODULE,
	__FB_DEFAULT_DEFERRED_OPS_RDWR(x68k_gv),
	__FB_DEFAULT_DEFERRED_OPS_DRAW(x68k_gv),
	.fb_mmap = x68k_nug_mmap,
	.fb_ioctl = x68k_nug_ioctl,
	.fb_setcolreg = setcolreg,
	.fb_setcmap = setcmap,
};

int __init x68k_gvram_init(bool sixteen)
{
	static const u16 t512[8] = {0x5b,0x09,0x11,0x51,0x237,5,0x28,0x228};
	static const u16 t768[8] = {0x89,0x0e,0x1c,0x7c,0x237,5,0x28,0x228};
	struct fb_info *info;
	int i, size, ret = -ENOMEM;

	c16 = sixteen;
	width = c16 ? 768 : 512;
	size = PAGE_ALIGN(width * 512);
	info = framebuffer_alloc(0, NULL);
	if (!info)
		return -ENOMEM;
	gvram = (unsigned long)ioremap(GVRAM, c16 ? 0x200000 : 0x80000);
	shadow = vzalloc(size);
	if (!gvram || !shadow)
		goto free;

	W(0xe82600) = 0;
	CRTC(21) = 0;
	CRTC(23) = 0;
	for (i = 0; i < 8; i++)
		CRTC(i) = (c16 ? t768 : t512)[i];
	CRTC(20) = c16 ? 0x416 : 0x115;	/* 31 kHz; 1024 x 1024 x 16, or 512 x 512 x 256 */
	for (i = 12; i < 20; i++)	/* the graphics pages' scrolls */
		CRTC(i) = 0;
	*(volatile u8 *)0xe8e007 &= ~2;
	W(0xe82400) = c16 ? 4 : 1;
	W(0xe82500) = 0x12e4;		/* pages in order */
	for (i = 0; i < (c16 ? 0x200000 : 0x80000); i += 4)
		*(volatile u32 *)(gvram + i) = 0;
	if (c16)
		for (i = 0; i < 16; i++)
			W(0xe82000 + 2 * i) = grbi(pal16[i][0], pal16[i][1], pal16[i][2]);
	W(0xe82600) = c16 ? 0x10 : 0x03;	/* graphics only */
	*(volatile u8 *)0xe8e001 = 15;

	info->screen_buffer = shadow;
	info->screen_size = size;
	info->fix = (struct fb_fix_screeninfo) {
		.id = "X68000 graphics", .smem_len = size,
		.type = FB_TYPE_PACKED_PIXELS, .visual = FB_VISUAL_PSEUDOCOLOR,
		.line_length = width, .accel = FB_ACCEL_NONE,
	};
	info->var = (struct fb_var_screeninfo) {
		.xres = width, .yres = 512, .xres_virtual = width, .yres_virtual = 512,
		.bits_per_pixel = 8, .red = {0,8,0}, .green = {0,8,0}, .blue = {0,8,0},
	};
	info->fbops = &ops;
	info->flags = FBINFO_VIRTFB;
	info->pseudo_palette = pseudo;
	info->fbdefio = &defio;
	ret = fb_alloc_cmap(&info->cmap, 256, 0);
	if (ret)
		goto free;
	ret = fb_deferred_io_init(info);
	if (ret)
		goto cmap;
	fb_set_cmap(&info->cmap, info);
	ret = register_framebuffer(info);
	if (ret)
		goto defio_off;
	pr_info("X68000 graphics fb: %ux512, %d colors\n", width, c16 ? 16 : 256);
	ret = x68k_nug_init(info, 18031);
	if (ret)
		pr_warn("X68000 graphics fb: no pointer or blank count (%d)\n", ret);
	return 0;
defio_off:
	fb_deferred_io_cleanup(info);
cmap:
	fb_dealloc_cmap(&info->cmap);
free:
	vfree(shadow);
	if (gvram)
		iounmap((void __iomem *)gvram);
	framebuffer_release(info);
	return ret;
}
