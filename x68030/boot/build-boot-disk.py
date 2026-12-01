#!/usr/bin/env python3
"""Make the boot disk (SCSI ID 0): ROM -> standalone IPL -> 68030 stage2 -> Linux.

  build-boot-disk.py KERNEL.bin System.map CMDLINE_FILE OUTPUT.hds [--ram-mib 4] [--fpu auto]

From linux-pro68k's build-root-media.py (its 68030, disk-root profile): the
stage2 carries the kernel and the bootinfo (machine 15, 68030, RAM, command
line), moves itself to the top of RAM and the kernel to 0x1000, sets up the
68030's TC/TT registers and enters Linux. Run in the nugget-x68030 container.
"""
from pathlib import Path
import argparse, json, subprocess, tempfile
from stage2_layout import verify

here = Path(__file__).resolve().parent
p = argparse.ArgumentParser()
p.add_argument('kernel', type=Path)
p.add_argument('system_map', type=Path)
p.add_argument('cmdline', type=Path)
p.add_argument('output', type=Path)
p.add_argument('--ram-mib', type=int, default=4)
p.add_argument('--fpu', choices=['auto', 'none', '68881', '68882'], default='auto')
a = p.parse_args()
cmd = a.cmdline.read_text(encoding='ascii').strip()
if not cmd or len(cmd) > 255:
    p.error('kernel command line must be 1..255 characters')
end = [int(l.split()[0], 16) for l in a.system_map.read_text().splitlines() if l.endswith(' _end')][0]
kernel = a.kernel.read_bytes()
if end % 4096 or 0x1000 + ((len(kernel) + 3) & ~3) > end or end + 4096 > 0x300000:
    p.error('kernel + BSS + bootinfo past the low-RAM layout (end %#x)' % end)
ram = a.ram_mib << 20
if not 4 <= a.ram_mib <= 12:
    p.error('--ram-mib is 4..12')
base = 0xb00000 if a.ram_mib == 12 else ram - 0x80000
if 0x100000 + len(kernel) + 0x10000 > base:
    p.error('stage2 + kernel (%d bytes) reach the relocation area at %#x' % (len(kernel), base))
fpu = {'auto': 0, 'none': 0, '68881': 1, '68882': 2}[a.fpu]
with tempfile.TemporaryDirectory() as t:
    t = Path(t)
    h = t / 'stage2.h'
    h.write_text('#define KERNEL_END %#x\n#define HAVE_INITRD 0\n#define KERNEL_IMAGE %s\n'
                 '#define COMMAND_LINE %s\n#define TARGET_68030 1\n' % (end, json.dumps(str(a.kernel.resolve())), json.dumps(cmd))
                 + ('#define FPU_TYPE_030 %d\n' % fpu if fpu else '') + ('#define FPU_PROBE 1\n' if a.fpu == 'auto' else '')
                 + ('' if a.ram_mib == 12 else '#define STAGE2_BASE %#x\n#define STAGE2_STACK %#x\n#define RAM_BYTES %#x\n' % (base, ram - 0x10000, ram)))
    elf, binary = t / 'stage2.elf', t / 'stage2.bin'
    subprocess.run(['m68k-linux-gnu-gcc', '-m68030', '-nostdlib', '-static', '-Wl,--build-id=none',
                    '-Wl,-Ttext=%#x' % base, '-include', str(h), '-o', str(elf), str(here / 'stage2.S')], check=True)
    subprocess.run(['m68k-linux-gnu-objcopy', '-O', 'binary', str(elf), str(binary)], check=True)
    layout = verify(elf, binary, kernel, b'', cmd, cpu='68030', ram=ram, fpu030=fpu)
    ipl_o, ipl_elf, ipl = t / 'ipl.o', t / 'ipl.elf', t / 'ipl.bin'
    subprocess.run(['m68k-linux-gnu-as', '-m68000', '-o', str(ipl_o), str(here / 'ipl.S')], check=True)
    subprocess.run(['m68k-linux-gnu-ld', '-Ttext=0x2000', '-e', '_start', '-o', str(ipl_elf), str(ipl_o)], check=True)
    subprocess.run(['m68k-linux-gnu-objcopy', '-O', 'binary', str(ipl_elf), str(ipl)], check=True)
    for f in (a.output, a.output.with_suffix('.json')):
        f.unlink(missing_ok=True)
    subprocess.run(['python3', str(here / 'make-standalone-media.py'), '--ipl', str(ipl), '--kernel', str(binary),
                    '--output', str(a.output), '--size-mib', '8'], check=True, stdout=subprocess.DEVNULL)
print('%s: kernel %d bytes, end %#x, %s' % (a.output, len(kernel), end, cmd))
