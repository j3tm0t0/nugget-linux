// SPDX-License-Identifier: GPL-2.0
/*
 * X68000 mouse, on SCC channel B (Inside X68000, "Keyboard/mouse").
 *
 * The mouse sends a packet when MSCTRL goes from high to low: on the body's
 * connector MSCTRL is the SCC's RTSB pin (asserting RTS, WR5 bit 1, drives
 * it low). A packet is three bytes at 4800 bps, 8 data bits, 2 stop bits:
 * status (bit 0 left button, bit 1 right, bits 4-7 X/Y over/underflow),
 * then X and Y moves, signed, right and down positive, since the last
 * packet. (Bit 0 is the left button: the book's first printings have the
 * two swapped; pix68k checks it against the IPL ROM's _MS_GETDT.)
 *
 * A mouse plugged into the keyboard gets MSCTRL from the keyboard's CPU
 * instead, by the command $40 | level sent to the keyboard (the MFP's
 * USART, 2400 bps). Its data line joins the body's, so both are driven.
 *
 * While the input device is open, a timer takes MSCTRL high one jiffy and
 * low the next: a packet every 20 ms at HZ 100. The bytes come in through
 * the SCC's receive interrupt, which the BSP's SCC handler passes here
 * (x68k_mouse_rx()). A packet that hasn't come whole by the next request
 * is dropped.
 */
#include <linux/init.h>
#include <linux/input.h>
#include <linux/jiffies.h>
#include <linux/kernel.h>
#include <linux/timer.h>

#define SCCB_CTRL (*(volatile u8 *)0xe98001)
#define SCCB_DATA (*(volatile u8 *)0xe98003)
#define MFP(n) (*(volatile u8 *)(0xe88001 + 2 * (n)))
#define MFP_TSR 22
#define MFP_UDR 23
#define KBD_MSCTRL 0x40		/* | 1: MSCTRL high */

#define ST_LEFT		0x01
#define ST_RIGHT	0x02

static struct input_dev *mouse_dev;
static struct timer_list mouse_timer;
static bool mouse_on;
static u8 pkt[3];
static int npkt = 3;		/* bytes of pkt[] received (3: none awaited) */

static void scc_delay(void)
{
	asm volatile("nop; nop; nop; nop; nop; nop; nop; nop" ::: "memory");
}

static void wrb(u8 reg, u8 val)
{
	SCCB_CTRL = reg;
	scc_delay();
	SCCB_CTRL = val;
	scc_delay();
}

/* Called by the BSP's SCC interrupt handler with each byte from channel B. */
void x68k_mouse_rx(u8 c);
void x68k_mouse_rx(u8 c)
{
	int dx, dy;

	if (npkt >= 3)
		return;
	pkt[npkt++] = c;
	if (npkt < 3 || !mouse_dev)
		return;
	dx = (s8)pkt[1];
	dy = (s8)pkt[2];
	input_report_rel(mouse_dev, REL_X, dx);
	input_report_rel(mouse_dev, REL_Y, dy);
	input_report_key(mouse_dev, BTN_LEFT, !!(pkt[0] & ST_LEFT));
	input_report_key(mouse_dev, BTN_RIGHT, !!(pkt[0] & ST_RIGHT));
	input_sync(mouse_dev);
}

/* the keyboard's MSCTRL, if its transmit buffer is free (a byte is 4 ms) */
static void kbd_msctrl(int high)
{
	if (MFP(MFP_TSR) & 0x80)
		MFP(MFP_UDR) = KBD_MSCTRL | high;
}

/* MSCTRL high one jiffy, low the next: at low the mouse sends */
static void mouse_request(struct timer_list *t)
{
	static bool high;
	unsigned long flags;

	if (!mouse_on)
		return;
	high = !high;
	local_irq_save(flags);
	if (!high)
		npkt = 0;
	wrb(5, high ? 0x60 : 0x62);	/* Tx 8 bits; RTS on: MSCTRL low */
	kbd_msctrl(high);
	local_irq_restore(flags);
	mod_timer(&mouse_timer, jiffies + 1);
}

static int mouse_open(struct input_dev *dev)
{
	mouse_on = true;
	mod_timer(&mouse_timer, jiffies + 1);
	return 0;
}

static void mouse_close(struct input_dev *dev)
{
	mouse_on = false;
	timer_delete_sync(&mouse_timer);
	npkt = 3;
}

static int __init x68k_mouse_init(void)
{
	struct input_dev *dev;
	unsigned long flags;
	int ret;

	dev = input_allocate_device();
	if (!dev)
		return -ENOMEM;
	dev->name = "X68000 mouse";
	dev->phys = "x68k-scc/mouse";
	dev->id.bustype = BUS_HOST;
	dev->open = mouse_open;
	dev->close = mouse_close;
	input_set_capability(dev, EV_REL, REL_X);
	input_set_capability(dev, EV_REL, REL_Y);
	input_set_capability(dev, EV_KEY, BTN_LEFT);
	input_set_capability(dev, EV_KEY, BTN_RIGHT);
	timer_setup(&mouse_timer, mouse_request, 0);

	/*
	 * Channel B: x16 clock, 8 bits, 2 stop bits, no parity, at 4800 bps
	 * from the baud rate generator: 5 MHz / (2 * 16 * (TC + 2)), TC 31.
	 * Receive interrupts on every character (the SCC's master enable and
	 * vector are the BSP's, shared with channel A).
	 */
	local_irq_save(flags);
	wrb(4, 0x4c);
	wrb(3, 0xc0);
	wrb(5, 0x60);
	wrb(10, 0);
	wrb(11, 0x50);
	wrb(12, 31);
	wrb(13, 0);
	wrb(14, 3);
	wrb(3, 0xc1);
	while (SCCB_CTRL & 1)	/* anything left from the ROM */
		(void)SCCB_DATA;
	wrb(1, 0x10);
	local_irq_restore(flags);

	ret = input_register_device(dev);
	if (ret) {
		input_free_device(dev);
		return ret;
	}
	mouse_dev = dev;
	pr_info("X68000 mouse on SCC-B, 4800 bps\n");
	return 0;
}
device_initcall(x68k_mouse_init);
