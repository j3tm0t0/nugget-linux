# Nugget Linux on the X68000 (68000, no MMU)

Upstream's NugDesk from its `nugdesk` branch, and its apps, on a 68000 X68000
with SCSI inside: 768 x 512 in 1 bit, 12 MB. Checked in an emulator (pix68k,
68000 at 24 MHz, 12 MB) and, on 2026-12-31, on a real Compact XVI (REDZONE,
24 MHz, 12 MB, a BlueSCSI v2): it boots, and the desktop, the disk's windows,
Solitaire, Bricks and NugTerm run. The mouse there was `kmctl`'s or a
script's; the machine's own keyboard works, its own mouse isn't tried yet.
The desktop of 0.6 is the `x68000` branch.

The kernel is linux-pro68k's (its 68000 X68000 port, a private repository):
taken from its checkout at build time, with `kernel/` here added to it.

## Build

In the `nugget-x68000-nugdesk` container (this tree at /nugget, linux-pro68k at
/pro68k, a volume at /work with linux-pro68k's toolchain), once:

    docker exec nugget-x68000-nugdesk /nugget/x68000/build-cc1.sh      # 8 minutes
    docker exec nugget-x68000-nugdesk /nugget/x68000/setup-build.sh

then `x68000/build.sh` on the host, each time. It leaves in `build/media`:

- `nugget-id0.hds`: SCSI ID 0, boots; read only (the system runs from RAM)
- `nugget-id1.hds`: SCSI ID 1, the HFS disk "Nugget HD", the only one written

`tools/run-pix.py` boots them in the emulator; `tools/mouse-plan.py` makes
its mouse events. Type `nugdesk` at the machine's own keyboard: started from
the serial shell in the background it has no keyboard (the keys go to the
screen's shell). Close it with Option-Q, not `kill`: it takes a TERM as the
system going down, and waits.

## The keyboard and the mouse from a shell

`kmctl` (tools/kmctl.c, on the boot disk) makes a keyboard and mouse of its
own with the kernel's uinput, so the console, NugDesk and the games all take
what it does as the real ones':

    kmctl 'type nugdesk\n' 'wait 9000' 'move 21 9' click
    kmctl 'move 300 177' down 'glide 160 330 1500' up      # a drag: one run
    kmctl 'key opt+n' 'wait 5000' 'type ls\n'              # Option-N, NugTerm

With no arguments it takes a command a line (`kmctl < FILE`). The commands
are at the top of its source. What's held is let go when it ends. `move`
goes by the corner the first time in a run, to know where it is.

`tools/xser.py` is for the computer the serial port is on: a shell command,
or kmctl's, run on the X68000, and its exit status. So, by ssh to that one:

    ssh HOST "xser.py run 'uname -a'"
    ssh HOST "xser.py km 'move 21 9' click"

## What differs from the Plus

- User programs get a bus error on the video RAM, so NugDesk draws in RAM and
  the kernel puts the parts that changed on the screen (`NUGFB_PUT`).
- So no app draws on the screen itself. The two games that need the whole
  screen, **Legend of Moof and Super Action Guy, don't run**.
  Time Guy 3D runs in its window, through the desktop: slow (3 frames a second).
  GB Emu opens; not tried with a ROM.
- The toolchain needs `docker/patches/gcc` (`build-cc1.sh`): without it
  programs read words at odd addresses. The build checks for that (but for
  two games whose own code tells odd from even).
- No sound, no network.
- The SCSI driver is linux-pro68k's from before its faster one (#128), whose
  boot stalls in our pix68k (`build-kernel.sh`: `SCSI_REF`).
