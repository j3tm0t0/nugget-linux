// SPDX-License-Identifier: GPL-2.0
/*
 * What NugDesk and its apps ask of a screen driver, as the SE/30's macfb has
 * it in upstream's patch, so the 68030 Macs' programs run here as they are:
 *
 *  - /dev/kcursor: the pointer, drawn by the kernel at each vertical blank
 *    from a page shared with the desktop (asm/macplus_cursor.h);
 *  - the blanks' count, 60.15 a second whatever the screen's own rate, in a
 *    page mapped read only at NUG_VBL_OFF, and MACPLUSFB_VBLS and _WAITVBL;
 *
 * and the X68000's own: while /dev/kcursor has an owner (the desktop runs),
 * the screen's two colors are swapped (a set pixel is black, as on a Mac)
 * and it's shown from its first line (the console scrolls by panning).
 *
 * The blank is V-DISP, the MFP's GPIP4 (vector 0x46), as it falls.
 */
#include <linux/fb.h>
#include <linux/console.h>
#include <linux/init.h>
#include <linux/input.h>
#include <linux/interrupt.h>
#include <linux/miscdevice.h>
#include <linux/mm.h>
#include <linux/slab.h>
#include <linux/uaccess.h>
#include <linux/wait.h>
#include <asm/cacheflush.h>
#include <asm/irq.h>
#include "x68k-nugget.h"

static unsigned char *kcur_screen;	/* the text VRAM; NULL: no owner */
#define MPC_SCREEN(c)	kcur_screen
#include <asm/macplus_cursor.h>

#define MACPLUSFB_VBLS		_IOR('F', 0x91, unsigned long)
#define MACPLUSFB_WAITVBL	_IOW('F', 0x93, unsigned long)
#define NUG_VBL_OFF		0x01000000
#define VBL_US			16626	/* the Mac's: 60.15 a second */
#define VBL_IRQ			(IRQ_USER + 6)

static struct fb_info *screen;
static unsigned int frame_us;
static unsigned long *vbls;
static DECLARE_WAIT_QUEUE_HEAD(vbl_wait);
static struct macplus_cursor *kcur;	/* alone in its page */
static struct file *kcur_owner;

bool x68k_nug_swapped(void)
{
	return kcur_screen;
}

/* The programs write the page through their own uncached mapping: drop the
 * kernel's cached copy before reading it (the 68030's cache writes through). */
static void kcur_fresh(void)
{
	cache_clear(virt_to_phys(kcur), sizeof(*kcur));
}

static irqreturn_t vbl_irq(int irq, void *unused)
{
	static unsigned int acc;
	struct macplus_cursor *c = kcur;

	acc += frame_us;
	if (acc >= VBL_US) {
		vbls[0] = (vbls[0] + acc / VBL_US) & 0x7fffffff;
		acc %= VBL_US;
		wake_up(&vbl_wait);
	}
	if (!kcur_screen)
		return IRQ_HANDLED;
	kcur_fresh();
	if (c->on && !c->busy &&
	    (!c->drawn || c->x - c->hotx != c->dx || c->y - c->hoty != c->dy)) {
		int was = c->drawn, ox = c->dx, oy = c->dy;

		if (screen->fbdefio)
			flush_cache_all();	/* (it saves what's under it) */
		mpc_update(c);
		c->kmoves++;
		if (screen->fbdefio) {
			if (was)
				x68k_gvram_update(ox, oy, ox + 16, oy + c->h);
			x68k_gvram_update(c->dx, c->dy, c->dx + 16, c->dy + c->h);
		}
	}
	return IRQ_HANDLED;
}

static int accel(struct macplus_cursor *c, int d)
{
	int a = abs(d);

	if (a > c->thresh && c->scale > 1)
		a = c->thresh + (a - c->thresh) * c->scale;
	return d < 0 ? -a : a;
}

static void kcur_event(struct input_handle *h, unsigned int type, unsigned int code, int value)
{
	struct macplus_cursor *c = kcur;
	unsigned long flags;

	if (type != EV_REL || (code != REL_X && code != REL_Y))
		return;
	local_irq_save(flags);
	if (kcur_screen) {
		kcur_fresh();
		if (c->on && code == REL_X)
			c->x = clamp(c->x + accel(c, value), (int)c->minx, (int)c->maxx);
		else if (c->on)
			c->y = clamp(c->y + accel(c, value), (int)c->miny, (int)c->maxy);
	}
	local_irq_restore(flags);
}

static int kcur_connect(struct input_handler *handler, struct input_dev *dev,
			const struct input_device_id *id)
{
	struct input_handle *h = kzalloc(sizeof(*h), GFP_KERNEL);
	int ret;

	if (!h)
		return -ENOMEM;
	h->dev = dev;
	h->handler = handler;
	h->name = "kcursor";
	ret = input_register_handle(h);
	if (ret)
		goto free;
	ret = input_open_device(h);
	if (!ret)
		return 0;
	input_unregister_handle(h);
free:
	kfree(h);
	return ret;
}

static void kcur_disconnect(struct input_handle *h)
{
	input_close_device(h);
	input_unregister_handle(h);
	kfree(h);
}

static const struct input_device_id kcur_ids[] = {
	{
		.flags = INPUT_DEVICE_ID_MATCH_EVBIT | INPUT_DEVICE_ID_MATCH_RELBIT,
		.evbit = { BIT_MASK(EV_REL) },
		.relbit = { BIT_MASK(REL_X) | BIT_MASK(REL_Y) },
	},
	{ },
};

static struct input_handler kcur_handler = {
	.event = kcur_event,
	.connect = kcur_connect,
	.disconnect = kcur_disconnect,
	.name = "kcursor",
	.id_table = kcur_ids,
};

static DEFINE_MUTEX(kcur_lock);

static int kcur_mmap(struct file *f, struct vm_area_struct *vma)
{
	if (vma->vm_pgoff || vma->vm_end - vma->vm_start != PAGE_SIZE)
		return -EINVAL;
	mutex_lock(&kcur_lock);
	if (!kcur_owner) {		/* the first: the desktop */
		struct fb_var_screeninfo var = screen->var;
		unsigned long flags;

		var.xoffset = var.yoffset = 0;
		if (screen->fbops->fb_pan_display) {
			console_lock();
			fb_pan_display(screen, &var);
			console_unlock();
		}
		local_irq_save(flags);
		memset(kcur, 0, sizeof(*kcur));
		kcur_owner = f;
		kcur_screen = (unsigned char __force *)screen->screen_base;
		local_irq_restore(flags);
		if (!screen->fbdefio)
			x68k_video_colors();
	}
	mutex_unlock(&kcur_lock);
	vma->vm_page_prot = pgprot_noncached(vma->vm_page_prot);
	return remap_pfn_range(vma, vma->vm_start, virt_to_phys(kcur) >> PAGE_SHIFT,
			       PAGE_SIZE, vma->vm_page_prot);
}

static int kcur_release(struct inode *inode, struct file *f)
{
	unsigned long flags;

	mutex_lock(&kcur_lock);
	if (f == kcur_owner) {
		local_irq_save(flags);
		kcur_screen = NULL;
		kcur_owner = NULL;
		memset(kcur, 0, sizeof(*kcur));
		local_irq_restore(flags);
		if (!screen->fbdefio)
			x68k_video_colors();
	}
	mutex_unlock(&kcur_lock);
	return 0;
}

static const struct file_operations kcur_fops = {
	.owner = THIS_MODULE,
	.mmap = kcur_mmap,
	.release = kcur_release,
};

static struct miscdevice kcur_dev = {
	.minor = MISC_DYNAMIC_MINOR,
	.name = "kcursor",
	.fops = &kcur_fops,
};

int x68k_nug_ioctl(struct fb_info *info, unsigned int cmd, unsigned long arg)
{
	if (!vbls)
		return -ENOTTY;
	switch (cmd) {
	case MACPLUSFB_VBLS:
		return put_user(READ_ONCE(vbls[0]), (unsigned long __user *)arg);
	case MACPLUSFB_WAITVBL:
		return wait_event_interruptible(vbl_wait,
				READ_ONCE(vbls[0]) != (arg & 0x7fffffff));
	}
	return -ENOTTY;
}

int x68k_nug_mmap(struct fb_info *info, struct vm_area_struct *vma)
{
	if (vma->vm_pgoff != NUG_VBL_OFF >> PAGE_SHIFT)
	{
		int ret;

		if (!info->fbdefio)
			return fb_io_mmap(info, vma);
		ret = fb_deferred_io_mmap(info, vma);
		vma->vm_page_prot = pgprot_noncached(vma->vm_page_prot);
		return ret;
	}
	if (!vbls || (vma->vm_flags & VM_WRITE) || vma->vm_end - vma->vm_start != PAGE_SIZE)
		return -EINVAL;
	vm_flags_clear(vma, VM_MAYWRITE);
	vma->vm_page_prot = pgprot_noncached(vma->vm_page_prot);
	return remap_pfn_range(vma, vma->vm_start, virt_to_phys(vbls) >> PAGE_SHIFT,
			       PAGE_SIZE, vma->vm_page_prot);
}

/* after the framebuffer's registered; us: its frame's length */
int __init x68k_nug_init(struct fb_info *info, unsigned int us)
{
	int ret = -ENOMEM;

	BUILD_BUG_ON(sizeof(struct macplus_cursor) > PAGE_SIZE);
	screen = info;
	frame_us = us;
	kcur = (struct macplus_cursor *)get_zeroed_page(GFP_KERNEL);
	vbls = (unsigned long *)get_zeroed_page(GFP_KERNEL);
	if (!kcur || !vbls)
		goto fail;
	ret = request_irq(VBL_IRQ, vbl_irq, 0, "v-disp", vbls);
	if (ret)
		goto fail;
	ret = misc_register(&kcur_dev);
	if (ret)
		goto fail_irq;
	ret = input_register_handler(&kcur_handler);
	if (!ret)
		return 0;
	misc_deregister(&kcur_dev);
fail_irq:
	free_irq(VBL_IRQ, vbls);
fail:
	free_page((unsigned long)kcur);
	free_page((unsigned long)vbls);
	kcur = NULL;
	vbls = NULL;
	return ret;
}
