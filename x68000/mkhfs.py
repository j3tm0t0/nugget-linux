#!/usr/bin/env python3
"""The X68000's Mac (HFS) disk: mkhfs.py APPS OUT.hds [SIZE_MB]

APPS has Applications and Games folders of the SDK's programs
(build-userland.sh's /work/apps); on the disk each is of type APPL and
creator NUGL, as floppy/mkappsdisk.py's are. The whole SCSI disk is the
volume, "Nugget HD" -- no partition map. Needs machfs."""
import os
import sys
import time

import machfs


def main():
    src, out = sys.argv[1:3]
    size = int(sys.argv[3]) if len(sys.argv) > 3 else 5
    vol = machfs.Volume()
    vol.name = 'Nugget HD'
    vol.crdate = vol.mddate = int(time.time()) + 2082844800
    for folder in ('Applications', 'Games'):
        f = machfs.Folder()
        for name in sorted(os.listdir(os.path.join(src, folder))):
            app = machfs.File()
            app.type, app.creator = b'APPL', b'NUGL'
            app.data = open(os.path.join(src, folder, name), 'rb').read()
            f[name] = app
        vol[folder] = f
    disk = vol.write(size=size << 20, align=512, desktopdb=False, bootable=False)
    open(out, 'wb').write(disk)
    print('wrote %s: %d KB' % (out, len(disk) // 1024))


main()
