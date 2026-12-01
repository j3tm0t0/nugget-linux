#!/usr/bin/env python3
"""mouse-plan.py START STEPS...: pix68k --mouse events from a little script.

  START       first frame
  x,y         move the pointer there (from where it is; it starts at the
              screen's centre, 384,256), 4 pixels a frame (no acceleration)
  click       press and release the left button
  down / up   press / release
  wait:N      N frames
  shot:PATH   (printed to stderr as F:PATH, for --shot-at)
"""
import sys
f = int(sys.argv[1]); x, y = 384, 256; b = 0; ev = []; shots = []
for s in sys.argv[2:]:
    if s == 'click':
        ev += ['%d:0:0:1' % f, '%d:0:0:0' % (f + 6)]; f += 20
    elif s in ('down', 'up'):
        b = 1 if s == 'down' else 0; ev.append('%d:0:0:%d' % (f, b)); f += 6
    elif s.startswith('wait:'):
        f += int(s[5:])
    elif s.startswith('shot:'):
        shots.append('%d:%s' % (f, s[5:]))
    else:
        tx, ty = map(int, s.split(','))
        while (x, y) != (tx, ty):
            dx = max(-4, min(4, tx - x)); dy = max(-4, min(4, ty - y))
            ev.append('%d:%d:%d:%d' % (f, dx, dy, b)); x += dx; y += dy; f += 1
        f += 4
print(','.join(ev))
print(','.join(shots), file=sys.stderr)
print('# last frame %d' % f, file=sys.stderr)
