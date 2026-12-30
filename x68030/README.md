# Nugget Linux on the Sharp X68030, 12 MB

Upstream's NugDesk from its `nugdesk` branch, as the SE/30 has it (`mac030/`),
on an X68030 with a 68882 and 12 MB. Checked in pix68k only, not yet on a real
machine. The 4 MB port, with the desktop of 0.6, is the `x68030` branch.

The desktop and its apps are upstream's sources built as the SE/30's
(`-DSE30`, glibc). They read the screen's size from the framebuffer; what else
they ask of the kernel is in `kernel/x68k-nugget.c`: `/dev/kcursor`, the
pointer drawn at each vertical blank (V-DISP), and the blanks' count. While
the desktop runs, that driver also swaps the text plane's two colors, so a set
pixel is black. Changed in upstream's files:

- `userland/nugapp/nugapp.c`, `moof.c`: full screen on a 1-bit screen bigger
  than the Mac's (512 x 342 in the middle);
- `userland/nugdesk.c`: the machine's name can be given (`-DMACHINE`).

The desktop starts at boot (`/etc/default/nugdesk`). OPT.2 is Command. The
root is ext2, mounted read-write: use Shut Down, not the switch alone.

## Screens

`x68k_video=` on the kernel's command line; `make-disks.sh` makes a boot disk
for each, `MODE=16c ./run.sh` runs one:

| x68k_video | screen | |
| --- | --- | --- |
| 16 | 768x512, 1 bit | text VRAM, drawn on directly: the fastest |
| 18 | 1024x848, 1 bit | the same, interlaced |
| 19 | 640x480, 1 bit | the same |
| 8 | 512x512, 256 colors | the pixels are wider than high |
| 16c | 768x512, 16 colors | upstream's 256 colors, dithered |

The color ones run upstream's color desktop (`nugdesk8`). Graphics VRAM takes a
word a pixel, so `kernel/x68k-gvram.c` keeps an 8-bit screen in memory and
copies what changed.

Not here yet: sound, a network card (only the loopback), floppies,
and what upstream builds apart: Dillo, NugMail, NugFTP, NugWrite, ClassiCube,
nugpkg. FrogSurf's source isn't public. NugMon's "Block" is as on the Macs.

## Building

Docker, on macOS too:

```sh
cd x68030
docker build -t nugget-x68k-nugdesk .
docker volume create nugget-x68k-nugdesk-work
docker run -d --name nugget-x68k-nugdesk -v nugget-x68k-nugdesk-work:/work -v "$PWD/..":/nugget nugget-x68k-nugdesk sleep infinity
docker exec nugget-x68k-nugdesk /nugget/x68030/setup-build.sh   # the sources
docker exec nugget-x68k-nugdesk /nugget/x68030/build-kernel.sh
docker exec nugget-x68k-nugdesk /nugget/x68030/build-root.sh    # BusyBox, NugDesk, the apps
docker exec nugget-x68k-nugdesk /nugget/x68030/make-disks.sh    # build/media: ID 0 boot, 1 root, 2 swap
./run.sh            # pix68k, in a window (NEW=1: on fresh copies of the disks)
```

The emulator, its ROMs and the X68030 IPL ROM go in `build/emu` (not in git).
`tools/run-pix.py --ram 12 --fpu` runs it without a window, for tests.
