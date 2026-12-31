#!/usr/bin/env python3
"""The real machine's serial shell, from the computer its port is on (or by
ssh to that): a command run there and what it said, the keyboard and the
mouse (kmctl), and a log of all that comes.

  xser.py run 'uname -a'                   a shell command; its exit status
  xser.py km 'move 21 9' click 'wait 500'  kmctl, a command an argument
  xser.py km < FILE                        the same, a command a line
  xser.py log                              the log's end
  xser.py start | stop                     the logger (run and km start it)

Only the logger has the port open; it types what is put in LOG.send.
XSER_TTY, XSER_LOG, XSER_BAUD: /dev/tty-redzone, ~/xser.log, 78125.
"""
import fcntl, os, re, select, shlex, signal, struct, subprocess, sys, time

TTY = os.environ.get('XSER_TTY', '/dev/tty-redzone')
LOG = os.path.expanduser(os.environ.get('XSER_LOG', '~/xser.log'))
BAUD = int(os.environ.get('XSER_BAUD', 78125))
Q, PID = LOG + '.send', LOG + '.pid'


def logger():
    lock = open(PID, 'a+')
    fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
    lock.truncate(0); lock.write(str(os.getpid())); lock.flush()
    fd = os.open(TTY, os.O_RDWR | os.O_NOCTTY | os.O_NONBLOCK)
    # struct termios2 by TCSETS2: raw, CS8 | CREAD | CLOCAL | BOTHER (any speed)
    fcntl.ioctl(fd, 0x402C542B, struct.pack('4IB19s2I', 0, 0, 0o60 | 0o200 | 0o4000 | 0o10000,
                                            0, 0, bytes(19), BAUD, BAUD))
    out = open(LOG, 'ab', 0)
    todo = b''
    while True:
        if select.select([fd], [], [], .005 if todo else .05)[0]:
            out.write(os.read(fd, 4096))
        if todo:            # a byte at a time: its receive FIFO is 3 bytes
            os.write(fd, todo[:1]); todo = todo[1:]
        elif os.path.exists(Q):
            todo = open(Q, 'rb').read(); os.remove(Q)


def running():
    try:
        with open(PID) as f:
            fcntl.flock(f, fcntl.LOCK_EX | fcntl.LOCK_NB)
        return 0
    except FileNotFoundError:
        return 0
    except BlockingIOError:
        return int(open(PID).read() or 0)


def start():
    if running():
        return
    subprocess.Popen([sys.executable, os.path.abspath(__file__), 'logger'], start_new_session=True,
                     stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=open(LOG + '.err', 'w'))
    for i in range(30):
        time.sleep(.1)
        if running() and os.path.exists(LOG):
            return
    sys.exit('xser: the logger did not start: ' + open(LOG + '.err').read()[-300:])


def run(cmd, wait):
    start()
    at = os.path.getsize(LOG)
    tag = 'x%d' % (time.time() % 1e5)
    with open(Q + '.new', 'w') as f:
        f.write(cmd + '; echo "=%s:$?="\n' % tag)
    os.rename(Q + '.new', Q)
    end = time.time() + wait
    while time.time() < end:
        time.sleep(.1)
        with open(LOG, 'rb') as f:
            f.seek(at)
            t = f.read().replace(b'\r', b'').decode('utf-8', 'replace')
        m = re.search(r'=%s:(\d+)=' % tag, t)
        if m:
            t = t[:m.start()]
            echo = t.find(':$?="\n')    # (the line itself, echoed)
            sys.stdout.write(t[echo + 6:] if echo >= 0 else t)
            return int(m.group(1))
    print('xser: no answer in %d s (is a shell there? the log: %s)' % (wait, LOG), file=sys.stderr)
    return 124


def main(a):
    if not a or a[0] not in ('run', 'km', 'log', 'start', 'stop', 'logger'):
        sys.exit(__doc__)
    if a[0] == 'logger':
        logger()
    elif a[0] == 'start':
        start()
    elif a[0] == 'stop':
        if running():
            os.kill(running(), signal.SIGTERM)
    elif a[0] == 'log':
        sys.stdout.write(open(LOG, 'rb').read()[-3000:].replace(b'\r', b'').decode('utf-8', 'replace'))
    elif a[0] == 'run':
        return run(' '.join(a[1:]), 60)
    else:
        c = a[1:] or [l.rstrip('\r\n') for l in sys.stdin if l.strip()]
        # what the run itself takes: its waits and glides, and its typing
        t = sum(int(l.split()[-1]) / 1000 for l in c if re.match(r'(wait|glide)( \d+)+$', l))
        t += sum(len(l) for l in c) * .15 + 20
        return run('kmctl ' + ' '.join(map(shlex.quote, c)), t)


sys.exit(main(sys.argv[1:]))
