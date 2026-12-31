/*
 * kmctl: the keyboard and the mouse, from a shell (the serial port's, ssh's
 * ...): a keyboard and mouse of its own, made with the kernel's uinput, so
 * what it does reaches everything the real ones do -- the console's shell,
 * NugDesk, a game that reads the mouse itself.
 *
 *   kmctl 'move 21 9' click 'wait 500' 'type ls\n'	a command an argument
 *   kmctl < FILE, or just kmctl			a command a line
 *
 *   move X Y		the pointer to X,Y (first to the corner, to know where
 *			it is: once a run; "home" does so again)
 *   glide X Y MS	the same, but in MS, as a hand would
 *   rel DX DY		by so much from where it is
 *   home		to the top left corner
 *   down, up, click, dbl, rclick
 *   type TEXT		to the end of the line; \n Return, \t Tab, \e Esc, \\
 *   key [MOD+]KEY	ctrl+q, opt+n, shift+up, enter, f1, a ... (ctrl, cmd:
 *			CTRL; opt, alt: OPT.2)
 *   kdown KEY, kup KEY	held, and let go
 *   wait MS
 *
 * What's held is let go when it ends: a drag is one run. The characters'
 * keys are the console's keymap's, asked for (KDGKBENT). Needs
 * CONFIG_INPUT_UINPUT; nothing in it is the X68000's own.
 */
#include <errno.h>
#include <fcntl.h>
#include <linux/fb.h>
#include <linux/kd.h>
#include <linux/keyboard.h>
#include <linux/uinput.h>
#include <stdlib.h>
#include <string.h>
#include <sys/ioctl.h>
#include <unistd.h>

static int ui = -1, vt = -1;
static int px, py, known;	/* the pointer, once "home" has been */
static int sw = 768, sh = 512;
static unsigned char code[128];	/* a character's key; its top bit: shifted */
static unsigned char letter[128];	/* Caps Lock turns it over */

static const struct { const char *name; int key; } names[] = {
	{ "ctrl", KEY_LEFTCTRL }, { "cmd", KEY_LEFTCTRL }, { "opt", KEY_LEFTALT },
	{ "alt", KEY_LEFTALT }, { "shift", KEY_LEFTSHIFT }, { "enter", KEY_ENTER },
	{ "return", KEY_ENTER }, { "esc", KEY_ESC }, { "tab", KEY_TAB },
	{ "space", KEY_SPACE }, { "bs", KEY_BACKSPACE }, { "del", KEY_DELETE },
	{ "ins", KEY_INSERT }, { "home", KEY_HOME }, { "end", KEY_END },
	{ "pgup", KEY_PAGEUP }, { "pgdn", KEY_PAGEDOWN }, { "up", KEY_UP },
	{ "down", KEY_DOWN }, { "left", KEY_LEFT }, { "right", KEY_RIGHT },
	{ "caps", KEY_CAPSLOCK }, { "f1", KEY_F1 }, { "f2", KEY_F2 }, { "f3", KEY_F3 },
	{ "f4", KEY_F4 }, { "f5", KEY_F5 }, { "f6", KEY_F6 }, { "f7", KEY_F7 },
	{ "f8", KEY_F8 }, { "f9", KEY_F9 }, { "f10", KEY_F10 },
};
#define NNAMES	((int)(sizeof(names) / sizeof(names[0])))

static void say(const char *a, const char *b)
{
	write(2, "kmctl: ", 7);
	write(2, a, strlen(a));
	write(2, b, strlen(b));
	write(2, "\n", 1);
}

static void ms(int n)
{
	if (n >= 1000)
		sleep(n / 1000);
	usleep(n % 1000 * 1000);
}

static void put(int type, int c, int v)
{
	struct input_event e;

	memset(&e, 0, sizeof(e));
	e.type = type;
	e.code = c;
	e.value = v;
	write(ui, &e, sizeof(e));
}

static void key(int c, int v)
{
	put(EV_KEY, c, v);
	put(EV_SYN, SYN_REPORT, 0);
	ms(20);
}

static void rel(int dx, int dy)
{
	if (dx)
		put(EV_REL, REL_X, dx);
	if (dy)
		put(EV_REL, REL_Y, dy);
	put(EV_SYN, SYN_REPORT, 0);
	px += dx;
	py += dy;
	px = px < 0 ? 0 : px >= sw ? sw - 1 : px;
	py = py < 0 ? 0 : py >= sh ? sh - 1 : py;
}

/* to the corner: no more than the screen's size, and a wait for it to be
 * read -- what's past the edge would be taken from the next move, if the
 * two were read together */
static void home(void)
{
	rel(-sw, -sh);
	px = py = 0;
	known = 1;
	ms(300);
}

/* there, at most 4 pixels a report (more would be sped up, by a kernel
 * that draws the pointer), in t ms */
static void go(int x, int y, int t)
{
	int x0, y0, dx, dy, n, i;

	if (!known)
		home();
	x = x < 0 ? 0 : x >= sw ? sw - 1 : x;
	y = y < 0 ? 0 : y >= sh ? sh - 1 : y;
	x0 = px, y0 = py, dx = x - x0, dy = y - y0;
	n = ((abs(dx) > abs(dy) ? abs(dx) : abs(dy)) + 3) / 4;
	for (i = 1; i <= n; i++) {
		rel(x0 + dx * i / n - px, y0 + dy * i / n - py);
		/* (a sleep is a tick, 20 ms, at least) */
		if (t && t * i / n / 20 != t * (i - 1) / n / 20)
			ms(10);
	}
	ms(20);
}

static void keymap(void)
{
	struct kbentry k;
	int s, i;

	for (s = 1; s >= 0; s--)
		for (i = 127; i > 0; i--) {
			int c;

			k.kb_table = s ? K_SHIFTTAB : K_NORMTAB;
			k.kb_index = i;
			k.kb_value = K_HOLE;
			if (ioctl(vt, KDGKBENT, &k) < 0)
				continue;
			c = KVAL(k.kb_value);
			if ((KTYP(k.kb_value) != KT_LATIN && KTYP(k.kb_value) != KT_LETTER) || c > 127)
				continue;
			code[c] = i | (s ? 0x80 : 0);
			letter[c] = KTYP(k.kb_value) == KT_LETTER;
		}
	code['\n'] = code['\r'] = KEY_ENTER;
	code['\t'] = KEY_TAB;
	code[27] = KEY_ESC;
}

/* a character's key and whether shifted; 0: none has it */
static int char_key(int c, int *shift)
{
	char leds = 0;

	if (c <= 0 || c > 127 || !code[c])
		return 0;
	*shift = code[c] >> 7;
	if (letter[c] && !ioctl(vt, KDGKBLED, &leds) && (leds & K_CAPSLOCK))
		*shift ^= 1;
	return code[c] & 127;
}

static int type(const char *s)
{
	const char *text = s;
	int bad = 0;

	for (; *s; s++) {
		int c = (unsigned char)*s, k, sh_ = 0;

		if (c == '\\' && s[1]) {
			c = *++s;
			c = c == 'n' ? '\n' : c == 't' ? '\t' : c == 'e' ? 27 : c;
		}
		if (!(k = char_key(c, &sh_))) {
			bad = 1;
			continue;
		}
		if (sh_)
			key(KEY_LEFTSHIFT, 1);
		key(k, 1);
		key(k, 0);
		if (sh_)
			key(KEY_LEFTSHIFT, 0);
	}
	if (bad)
		say("no key for part of: ", text);
	return bad;
}

/* one key's name, its shift with it */
static int named(const char *s, int *shift)
{
	int i;

	*shift = 0;
	if (s[0] && !s[1])
		return char_key((unsigned char)s[0], shift);
	for (i = 0; i < NNAMES; i++)
		if (!strcmp(names[i].name, s))
			return names[i].key;
	return 0;
}

static int chord(char *s)
{
	int k[5], n = 0, i, shift;
	char *p;

	while (n < 4) {
		p = s[0] ? strchr(s + 1, '+') : NULL;
		if (p)
			*p = 0;
		if (!(k[n] = named(s, &shift)))
			return 1;
		if (shift) {
			k[n + 1] = k[n];
			k[n++] = KEY_LEFTSHIFT;
		}
		n++;
		if (!p)
			break;
		s = p + 1;
	}
	for (i = 0; i < n; i++)
		key(k[i], 1);
	while (n--)
		key(k[n], 0);
	return 0;
}

static void button(int b, int times)
{
	while (times--) {
		key(b, 1);
		key(b, 0);
	}
}

static int num(char **p)
{
	return strtol(*p, p, 10);
}

/* one command; 1: not understood */
static int run(char *l)
{
	char *a = l + strcspn(l, " ");
	int x, y, s;

	if (*a)
		*a++ = 0;
	if (!*l || *l == '#')
		return 0;
	if (!strcmp(l, "move") || !strcmp(l, "glide")) {
		x = num(&a), y = num(&a);
		go(x, y, *l == 'g' ? num(&a) : 0);
	} else if (!strcmp(l, "rel")) {
		x = num(&a), y = num(&a);
		rel(x, y);
		ms(20);
	} else if (!strcmp(l, "home"))
		home();
	else if (!strcmp(l, "down"))
		key(BTN_LEFT, 1);
	else if (!strcmp(l, "up"))
		key(BTN_LEFT, 0);
	else if (!strcmp(l, "click"))
		button(BTN_LEFT, 1);
	else if (!strcmp(l, "dbl"))
		button(BTN_LEFT, 2);
	else if (!strcmp(l, "rclick"))
		button(BTN_RIGHT, 1);
	else if (!strcmp(l, "type"))
		return type(a);
	else if (!strcmp(l, "key"))
		return chord(a);
	else if (!strcmp(l, "kdown") || !strcmp(l, "kup")) {
		if (!(x = named(a, &s)))
			return 1;
		key(x, l[1] == 'd');
	} else if (!strcmp(l, "wait"))
		ms(num(&a));
	else
		return 1;
	return 0;
}

static int line(char *l)
{
	static char was[80];

	strncpy(was, l, sizeof(was) - 1);
	if (!run(l))
		return 0;
	say("can't: ", was);
	return 1;
}

int main(int argc, char **argv)
{
	static struct uinput_user_dev d;
	static struct fb_var_screeninfo v;
	static char buf[512];
	int i, n = 0, k, bad = 0, fd;

	if ((ui = open("/dev/uinput", O_WRONLY)) < 0) {
		say("/dev/uinput: ", strerror(errno));
		return 1;
	}
	vt = open("/dev/tty0", O_RDWR | O_NOCTTY);
	if ((fd = open("/dev/fb0", O_RDONLY)) >= 0) {
		if (!ioctl(fd, FBIOGET_VSCREENINFO, &v))
			sw = v.xres, sh = v.yres;
		close(fd);
	}
	keymap();
	ioctl(ui, UI_SET_EVBIT, EV_KEY);
	ioctl(ui, UI_SET_EVBIT, EV_REL);
	ioctl(ui, UI_SET_RELBIT, REL_X);
	ioctl(ui, UI_SET_RELBIT, REL_Y);
	ioctl(ui, UI_SET_KEYBIT, BTN_LEFT);
	ioctl(ui, UI_SET_KEYBIT, BTN_RIGHT);
	for (i = 1; i < 128; i++)
		ioctl(ui, UI_SET_KEYBIT, i);
	strcpy(d.name, "kmctl");
	d.id.bustype = BUS_VIRTUAL;
	if (write(ui, &d, sizeof(d)) != sizeof(d) || ioctl(ui, UI_DEV_CREATE) < 0) {
		say("uinput: ", strerror(errno));
		return 1;
	}
	if (argc > 1) {
		for (i = 1; i < argc; i++)
			bad |= line(argv[i]);
	} else {
		while ((k = read(0, buf + n, sizeof(buf) - 1 - n)) > 0) {
			char *p = buf, *e;

			n += k;
			buf[n] = 0;
			while ((e = strchr(p, '\n'))) {
				*e = 0;
				if (e > p && e[-1] == '\r')
					e[-1] = 0;
				bad |= line(p);
				p = e + 1;
			}
			n -= p - buf;
			if (n >= (int)sizeof(buf) - 1)
				n = 0;		/* (a line too long: not one of ours) */
			memmove(buf, p, n);
		}
		buf[n] = 0;
		if (n)
			bad |= line(buf);
	}
	ms(40);
	ioctl(ui, UI_DEV_DESTROY);
	return bad;
}
