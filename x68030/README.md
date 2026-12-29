# Nugget Linux on the X68030

Nugget Linux's shell and its desktop, NugDesk, on a Sharp X68030: 68030 at 25 MHz
with its MMU, 4 MB of RAM, with or without a 68881/68882 (the boot loader
looks; without one the kernel emulates it), booting from SCSI. It runs on a real
X68030 (68030 25 MHz, 68882, 4 MB, BlueSCSI; NugDesk with the mouse since
2026-12-27: Time Guy 3D at 9 fps) and in the pix68k emulator.

## What's different from the Mac Plus

| | Mac Plus | X68030 |
|---|---|---|
| Kernel | Linux 7.3.5, 68000, no MMU | Linux 7.3.4, 68030 with the MMU |
| Programs | bFLT, uClibc-ng, run in place from a ROMfs in RAM | static ELF, musl, paged in from an ext2 disk |
| Disks | 800K floppies | SCSI: ID 0 boot, ID 1 root (ext2), ID 2 swap, ID 3 a Mac (HFS) disk with the apps |
| Screen | 512x342 | 768x512, text VRAM plane 0 (1 bit) |
| Mouse | quadrature, SCC DCD + VIA | serial, SCC channel B, 4800 bps |
| Networking | Asante EN/SC or SLIP | none (no NET in the kernel: it costs ~430 KB) |

The kernel's board support (`kernel/`) is linux-pro68k's 68030 MMU bring-up:
`x68k-mmu.c` (interrupts, MFP timer, SCC-A console), `x68k-scsi.c` (the
internal MB89352, PIO), `x68k-video.c` (text VRAM framebuffer) and
`x68k-keyboard.c` from its 68000 port, and its boot loader (`boot/`: the IPL
on the SCSI disk and the 68030 stage2). Nugget adds `x68k-mouse.c`, the
keyboard and mouse interrupts in `x68k-mmu.c`, and several writable SCSI IDs.

There are two desktops:

- `nugdesk`: 0.6's NugDesk (`userland/nugdesk.c`, `-DX68000 -DX68030`). It
  draws in memory and copies what's changed to the screen, which it maps.
  Nine games, Calculator, NugEdit and Scribble are on the HFS disk "Nugget
  HD" (ID 3). GB Emu isn't built (it's made around its translator, whose
  68000 code would need the 68030's instruction cache flushed), nor Legend
  of Moof and Super Action Guy (they take the whole screen).
- `desktop`: the Nano-X one, the Plus's until 0.6 (`desktop/Makefile.nugget`,
  `TARGET=x68030`), still here. It
  doesn't read the Mac ROM's Chicago font and cursors, and its programs lay
  out by `SCREEN_WIDTH` and `SCREEN_HEIGHT`.

Restart (or `reboot`) goes back in at the IPL ROM and boots again. Shut Down
(or `poweroff`) turns the machine off if the front switch is off; with it on,
which is how it was started, the console says "It is now safe to turn off the
power switch." and the switch then does it. (Restart and the message are
checked in pix68k, which has no power to turn off; neither on the real
machine yet.) NugMon shows Avail, the memory programs can have, where the
Macs' shows the largest free block, and the swap in use.

## Memory

The kernel is 1.77 MB, leaving 2340 KB. At the shell ~750 KB is free. With
NugDesk and its terminal, or NugDesk and Bricks: ~265 KB free, 184 to 212 KB
in swap; with Time Guy 3D: 272 KB free, 576 KB in swap (pix68k). With
the Nano-X desktop and a Terminal open: 280 KB free, 304 KB available, 92 KB in
swap (pix68k, after 75 seconds idle). Three programs open (Terminal, NugMon,
Calculator) still run, with ~270 KB free. On the real X68030 with those
three: 252 KB free, 260 KB available, 216 KB in swap.

The root (ID 1) is mounted read-only, as the Plus's ROMfs is; `/tmp` is in
RAM. `mount -o remount,rw /` to change it.

## Building

Docker, on macOS too (the kernel tree lives in a Docker volume):

```sh
cd x68030
docker build -t nugget-x68030 .
docker volume create nugget-x68030-work
docker run -d --name nugget-x68030 -v nugget-x68030-work:/work -v "$PWD/..":/nugget nugget-x68030 sleep infinity
docker exec nugget-x68030 /nugget/x68030/setup-build.sh    # sources, musl (once)
docker exec nugget-x68030 /nugget/x68030/build-kernel.sh
docker exec nugget-x68030 /nugget/x68030/build-userland.sh # BusyBox, the root
docker exec nugget-x68030 /nugget/x68030/build-desktop.sh  # Nano-X, the desktop
docker exec nugget-x68030 /nugget/x68030/build-nugdesk.sh  # NugDesk, its apps
docker exec nugget-x68030 /nugget/x68030/make-disks.sh
python3 -m venv build/venv && build/venv/bin/pip install machfs   # (once)
./make-hfs.sh                                              # the apps' disk
```

The disks are in `build/media`: `nugget-id0.hds` (boot), `nugget-id1.hds`
(root, 32 MB), `nugget-id2.hds` (swap, 8 MB) and `nugget-id3.hds` ("Nugget
HD", 5 MB). On a real X68030 they go on SCSI IDs 0 to 3 (a BlueSCSI needs `System=X68000` in its ini).

At the shell (on the screen, and on the RS-232C port at 78125 bps, 8N1),
type `nugdesk` (or `desktop`) at the machine's keyboard. From the serial
shell the desktop needs the
screen's keyboard named (or the server reads the serial port, the shell's
terminal, and the serial shell stops getting what you type):

```sh
CONSOLE=/dev/tty1 sh -c "exec desktop </dev/tty1 >/dev/tty1 2>&1" &
```

(The screen's own shell on tty1 still reads the keyboard then, and takes
some of the keys: for typing into the desktop, start it at the keyboard.)

## Running in pix68k

`tools/run-pix.py` boots the disks in pix68k (68030, 4 MB; `--fpu` adds a
68882) with the
serial port on TCP, and saves the screen at the end. The emulator, its ROMs
and the X68030 IPL ROM go in `build/emu` (not in git).

```sh
tools/run-pix.py build/run/a build/media/nugget-id{0,1,2}.hds \
  --id3 build/media/nugget-id3.hds --frames 9000 --type 'nugdesk\n' --type-after 2500
```

`--mouse` and `--shot-at` need a pix68k built with two test options (mouse
moves and screenshots at given frames); `tools/mouse-plan.py` writes the
mouse moves from a list of points and clicks.

It has to be a pix68k from 2026-12-01 on. Before that, an instruction at the
end of a page that had been paged out faulted for ever (the frame named the
next page): the shell didn't come back when NugDesk quit.

`swaptest KB PASSES PROCS` (in the root) fills more memory than there is and
checks what comes back from swap.

## Not done yet

- No floppies: the file manager's Mac disks, Floppy Saver and NuggetInstall
  are the Plus's (800K HFS through the IWM). The X68030's 1.2 MB drives have
  no driver.
- No networking, so no Network or FrogSurf. Settings can't set the clock
  (the Plus's RTC).
- The mouse on the keyboard's connector is driven (MSCTRL by keyboard
  command) but only the body's connector has been tested (pix68k).
