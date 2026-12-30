#!/usr/bin/env python3
"""Boot the X68000 build in pix68k (68000, 24 MHz, 12 MB) and log its serial.

  run-pix.py OUTDIR ID0.hds ID1.hds [ID2.hds] [--frames N] [--send FILE] [--after TEXT]
             [--press KEYS --press-after N] [--ram 4]

The emulator (a pix68k with the test options --scsi-in-rom, --mouse and
--shot-at) and its ROMs are in x68000/build/emu (not in git). User programs
get a bus error on the video RAM, as on the real machine; --lax: not.
SCC-A is a TCP port; what comes in is written to OUTDIR/serial.log. --send
types FILE's bytes (--gap apart: the receive FIFO is small) once
TEXT has been seen. The screen at the end is OUTDIR/screen.ppm (and .png).
"""
import argparse, os, socket, subprocess, sys, time
from pathlib import Path

here = Path(__file__).resolve().parents[1]
emu = here / 'build/emu'
p = argparse.ArgumentParser()
p.add_argument('out', type=Path)
p.add_argument('id0', type=Path)
p.add_argument('id1', type=Path)
p.add_argument('id2', type=Path, nargs='?')
p.add_argument('--frames', type=int, default=6000)
p.add_argument('--ram', type=int, default=12)
p.add_argument('--port', type=int, default=54480)
p.add_argument('--clock', default='24')
p.add_argument('--lax', action='store_true')
p.add_argument('--send', type=Path)
p.add_argument('--after', default='# ')
p.add_argument('--type', help='typed on the X68000 keyboard (\\n: Return)')
p.add_argument('--type-after', type=int)
p.add_argument('--press')
p.add_argument('--emu', type=Path, default=emu / 'pix68k', help='emulator binary')
p.add_argument('--mouse', help='F:dx:dy:buttons,... (a pix68k built with the test options)')
p.add_argument('--shot-at', help='F:path,... screenshots at frames (same)')
p.add_argument('--press-after', type=int)
p.add_argument('--gap', type=float, default=.003, help='seconds between typed bytes (host time; the emulator runs ~40x real time)')
a = p.parse_args()
a.out.mkdir(parents=True, exist_ok=True)
(a.out / 'states').mkdir(exist_ok=True)
cmd = [str(a.emu), '--cpu', '68000', '--clock', a.clock, '--no-boot-warn', '--sram-boot', 'scsi0',
       '--ram', str(a.ram), 
       '--rs232c', 'tcp:%d' % a.port, '--frames', str(a.frames), '--no-wait',
       '--no-audio', '--write-back', '--config', str(a.out / 'pix68k.cfg'),
       '--sram', str(a.out / 'sram.dat'), '--state-dir', str(a.out / 'states'),
       '--ipl', str(emu / 'IPLROMCO.DAT'), '--scsi-in-rom', str(emu / 'scsi16in.r'), '-r', str(emu / 'roms'),
       '--sc', '0', str(a.id0), '--sc', '1', str(a.id1), *(['--sc', '2', str(a.id2)] if a.id2 else []),
       '--screenshot', str(a.out / 'screen.ppm')]
if a.type:
    cmd += ['--type', a.type]
    if a.type_after is not None:
        cmd += ['--type-after', str(a.type_after)]
if a.mouse:
    cmd += ['--mouse', a.mouse]
if a.shot_at:
    cmd += ['--shot-at', a.shot_at]
if a.press:
    cmd += ['--press', a.press]
    if a.press_after is not None:
        cmd += ['--press-after', str(a.press_after)]
(a.out / 'pix68k.cfg').write_text('# run-pix.py\n')
send = a.send.read_bytes() if a.send else None
log = open(a.out / 'emulator.log', 'w')
wire = open(a.out / 'serial.log', 'wb')
proc = subprocess.Popen(cmd, stdout=log, stderr=subprocess.STDOUT,
                        env=dict(os.environ, SDL_VIDEODRIVER='dummy', SDL_AUDIODRIVER='dummy', **({} if a.lax else {'NUGGET_STRICT_VRAM': '1'})))
conn, got, sent, t0 = None, b'', send is None, time.monotonic()
try:
    while proc.poll() is None:
        if conn is None:
            try:
                conn = socket.create_connection(('127.0.0.1', a.port), .1)
                conn.settimeout(.1)
            except OSError:
                time.sleep(.02)
                continue
        try:
            d = conn.recv(65536)
            if d:
                wire.write(d); wire.flush(); got += d
        except socket.timeout:
            pass
        except OSError:
            break
        if not sent and a.after.encode() in got:
            conn.settimeout(0)	# (reading while typing must not wait)
            for b in send:
                conn.sendall(bytes([b])); time.sleep(a.gap)
                try:
                    d = conn.recv(65536)
                    if d:
                        wire.write(d); wire.flush(); got += d
                except (socket.timeout, BlockingIOError):
                    pass
                except OSError:
                    break
            conn.settimeout(.1)
            sent = True
    proc.wait()
finally:
    if conn:
        conn.close()
    wire.close(); log.close()
print('exit', proc.returncode, 'host %.1fs' % (time.monotonic() - t0))
ppm = a.out / 'screen.ppm'
if ppm.exists():
    subprocess.run(['sips', '-s', 'format', 'png', str(ppm), '--out', str(a.out / 'screen.png')],
                   stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
