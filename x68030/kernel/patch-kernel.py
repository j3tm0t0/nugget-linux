#!/usr/bin/env python3
"""Add the X68030 (Motorola MMU) BSP to a virgin Linux 7.3.4 tree.

  patch-kernel.py LINUX_TREE

The BSP is linux-pro68k's 68030 MMU bring-up (x68k-mmu.c, its SCSI driver,
the text-VRAM framebuffer and keyboard of its 68000 port), plus Nugget's
mouse. The files are copied in again on every run, so editing them here and
rebuilding is enough; the tree's own files are changed only once.
"""
from pathlib import Path
import shutil, sys

root = Path(sys.argv[1])
here = Path(__file__).resolve().parent


def change(file, old, new):
    p = root / file
    s = p.read_text()
    if new in s:
        return
    assert old in s, (file, old)
    p.write_text(s.replace(old, new, 1))


change('arch/m68k/Kconfig.machine', 'if M68KCLASSIC\n', '''if M68KCLASSIC

config X68K_MMU
	bool "Sharp X680x0 (68030 MMU)"
	depends on MMU
	select LEGACY_TIMER_TICK

config X68K_MMU_SCSI
	bool "X680x0 internal MB89352 PIO SCSI"
	depends on X68K_MMU && SCSI

config X68K_MMU_DESKTOP
	bool "X680x0 text VRAM framebuffer, keyboard and mouse"
	depends on X68K_MMU && INPUT && VT
	select FB
	select FB_CFB_FILLRECT
	select FB_CFB_COPYAREA
	select FB_CFB_IMAGEBLIT
	select FB_IOMEM_FOPS
	select FB_SYSMEM_HELPERS_DEFERRED

''')
change('arch/m68k/Kbuild', 'obj-y\t\t\t\t+= kernel/ mm/',
       'obj-y += kernel/ mm/\nobj-$(CONFIG_X68K_MMU) += x68k-mmu/')
d = root / 'arch/m68k/x68k-mmu'
d.mkdir(exist_ok=True)
(d / 'Makefile').write_text('''obj-y += x68k-mmu.o
obj-$(CONFIG_X68K_MMU_SCSI) += x68k-scsi.o
obj-$(CONFIG_X68K_MMU_DESKTOP) += x68k-video.o x68k-blit.o x68k-keyboard.o x68k-mouse.o x68k-nugget.o x68k-gvram.o
''')
for f in ['x68k-mmu.c', 'x68k-scsi.c', 'x68k-video.c', 'x68k-blit.S', 'x68k-keyboard.c', 'x68k-mouse.c',
          'x68k-nugget.c', 'x68k-gvram.c', 'x68k-nugget.h']:
    shutil.copyfile(here / f, d / f)
# the pointer's header, shared with the desktop: upstream's, from its patch
lines, on = [], False
for l in (here.parents[1] / 'patches/linux-7.3.5-macplus.patch').read_text(errors='replace').split('\n'):
    if l.startswith('diff --git'):
        on = l.endswith('b/arch/m68k/include/asm/macplus_cursor.h')
    elif on and l.startswith('+') and not l.startswith('+++'):
        lines.append(l[1:])
assert lines
(root / 'arch/m68k/include/asm/macplus_cursor.h').write_text('\n'.join(lines) + '\n')
change('arch/m68k/include/uapi/asm/bootinfo.h', '#define MACH_VIRT\t\t14',
       '#define MACH_VIRT\t\t14\n#define MACH_X68K_MMU 15 /* local, not an upstream-assigned machine ID */')
change('arch/m68k/include/asm/irq.h', '#if defined(CONFIG_COLDFIRE)',
       '#if defined(CONFIG_X68K_MMU)\n#define NR_IRQS 80\n#elif defined(CONFIG_COLDFIRE)')
change('arch/m68k/kernel/setup_mm.c', '\tdefault:\n\t\tpanic("No configuration setup");',
       '#ifdef CONFIG_X68K_MMU\n\tcase MACH_X68K_MMU:\n\t\tconfig_BSP(NULL,0);\n\t\tbreak;\n#endif\n\tdefault:\n\t\tpanic("No configuration setup");')
# I/O space, 0xe00000-0xffffff, mapped 1:1 and uncached
change('arch/m68k/kernel/head.S', 'L(mmu_init_done):', '''#ifdef CONFIG_X68K_MMU
 mmu_map #0x00e00000,#0x00e00000,#0x00200000,#_PAGE_NOCACHE_S
#endif
L(mmu_init_done):''')
# early serial output on SCC-A
change('arch/m68k/kernel/head.S', '\tmovel\tARG1,%d0\n\tcmpib', '''\tmovel\tARG1,%d0
#ifdef CONFIG_X68K_MMU
 lea 0x00e98005,%a1
1: btst #2,%a1@
 jeq 1b
 moveb %d0,%a1@(2)
 jra L(serial_putc_done)
#endif
\tcmpib''')
