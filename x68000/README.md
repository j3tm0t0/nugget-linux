# Nugget Linux on the X68000 (68000, no MMU)

NugDesk and the 0.6 apps on a 68000 X68000 with SCSI inside: 768 x 512, 12 MB,
aimed at a Compact XVI at 24 MHz. **Run in an emulator only so far** (pix68k,
68000 at 24 MHz, 12 MB); not on a real machine yet.

The kernel is linux-pro68k's (its 68000 X68000 port, a private repository):
taken from its checkout at build time, with `kernel/` here added to it.

## Build

In the `nugget-x68000` container (this tree at /nugget, linux-pro68k at
/pro68k, a volume at /work with linux-pro68k's toolchain), once:

    docker exec nugget-x68000 /nugget/x68000/build-cc1.sh      # 8 minutes
    docker exec nugget-x68000 /nugget/x68000/setup-build.sh

then `x68000/build.sh` on the host, each time. It leaves in `build/media`:

- `nugget-id0.hds`: SCSI ID 0, boots; read only (the system runs from RAM)
- `nugget-id1.hds`: SCSI ID 1, the HFS disk "Nugget HD", the only one written

`tools/run-pix.py` boots them in the emulator; `tools/mouse-plan.py` makes
its mouse events. At the console, Enter, then `nugdesk`.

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
