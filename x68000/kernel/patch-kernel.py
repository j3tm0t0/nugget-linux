#!/usr/bin/env python3
"""Nugget's additions to linux-pro68k's X68000 (68000, no MMU) kernel.

  patch-kernel.py LINUX_TREE

After linux-pro68k's own scripts/patch-kernel.py, and each time its
kernel/ files are copied in again (build-kernel.sh): the mouse, and an
ioctl that puts part of a picture in RAM on the screen (user programs may
not touch the text VRAM: the X68000 gives them a bus error there).
"""
from pathlib import Path
import shutil
import sys

root = Path(sys.argv[1])
here = Path(__file__).resolve().parent
bsp = root / 'arch/m68k/68000'


def change(p, old, new):
    s = p.read_text()
    if new in s:
        return
    assert s.count(old) == 1, (p, old)
    p.write_text(s.replace(old, new))


for f in ['x68k-mouse.c', 'x68k-fbput.S']:
    shutil.copyfile(here / f, bsp / f)
change(bsp / 'Makefile', 'x68k-iocscon.o\n', 'x68k-iocscon.o x68k-mouse.o x68k-fbput.o\n')

c = bsp / 'x68k.c'
change(c, 'static irqreturn_t tick(int irq, void *unused)\n{\n ++ticks;\n',
       'void x68k_mouse_tick(void);\nvoid x68k_mouse_rx(u8 c);\n'
       'static irqreturn_t tick(int irq, void *unused)\n{\n ++ticks;\n x68k_mouse_tick();\n')
change(c, ' int n=64;\n while ((SCC&1) && n--)',
       ' int n=64;\n /* channel B: the mouse (x68k-mouse.c) */\n'
       ' while ((REG(0xe98001)&1) && n--) { unsigned char c=REG(0xe98003); delay_scc(); x68k_mouse_rx(c); }\n'
       ' n=64;\n while ((SCC&1) && n--)')

v = bsp / 'x68k-video.c'
change(v, 'static const struct fb_ops ops = {\n', '''/*
 * NUGFB_PUT: a part of a picture in RAM (src: 1 bit a pixel, 128 bytes a
 * row, as the text VRAM) put at the same place on the screen. x and w are
 * bytes, made to begin and end on a long.
 */
struct nugfb_put { const void __user *src; u16 x, y, w, h; };
#define NUGFB_PUT _IOW('F', 0xa0, struct nugfb_put)
void x68k_fbput(void *dst, const void *src, unsigned long longs, unsigned long rows);
static int nug_ioctl(struct fb_info *info, unsigned int cmd, unsigned long arg)
{
 struct nugfb_put p;
 unsigned long src;
 unsigned int x1;
 if (cmd != NUGFB_PUT) return -ENOTTY;
 if (copy_from_user(&p, (void __user *)arg, sizeof(p))) return -EFAULT;
 src = (unsigned long)p.src;
 if ((src & 1) || p.x >= 128 || p.w > 128 - p.x || p.y >= 1024 || p.h > 1024 - p.y)
  return -EINVAL;
 if (!p.w || !p.h) return 0;
 x1 = (p.x + p.w + 3) & ~3; p.x &= ~3;
 src += p.y * 128;
 if (!access_ok((void __user *)src, p.h * 128)) return -EFAULT;
 x68k_fbput((void *)(0xe00000 + p.y * 128 + p.x), (void *)(src + p.x), (x1 - p.x) / 4, p.h);
 return 0;
}
static const struct fb_ops ops = {
 .fb_ioctl = nug_ioctl,
''')
change(v, '#include <linux/io.h>\n', '#include <linux/io.h>\n#include <linux/uaccess.h>\n')
