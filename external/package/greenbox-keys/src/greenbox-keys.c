// SPDX-License-Identifier: GPL-3.0-or-later
// greenbox-keys: keyboard helper for the GreenBox.
//
// Reads the Linux evdev keyboards directly, so it works alongside the
// emulator (SDL reads the same devices without grabbing them) and needs no
// change to the emulator.
//
//   greenbox-keys held [-v]     exit 0 if the power-on settings key (Space)
//                               is held down right now on any keyboard
//                               (-v: report the keyboards found on stderr)
//   greenbox-keys wait-release  wait (up to 10 s) until no key is held, then
//                               discard pending input on the terminal (stdin)
//   greenbox-keys watch         print one line per hot key, forever:
//                                 menu      Ctrl+Alt+O
//                                 volup     Volume Up key, or Ctrl+Alt+Up
//                                 voldown   Volume Down key, or Ctrl+Alt+Down
//                                 mute      Mute key
//                               (volume keys auto-repeat while held).
//                               Keyboards plugged in later are picked up.

#include <dirent.h>
#include <errno.h>
#include <fcntl.h>
#include <linux/input.h>
#include <poll.h>
#include <stdio.h>
#include <string.h>
#include <termios.h>
#include <time.h>
#include <unistd.h>

#define MAX_DEV 32
#define NBITS(x) ((((x) - 1) / (8 * sizeof(long))) + 1)
#define TEST_BIT(b, a) (((a)[(b) / (8 * sizeof(long))] >> ((b) % (8 * sizeof(long)))) & 1)

#define HELD_KEY KEY_SPACE
#define HOT_KEY KEY_O

static int fds[MAX_DEV];
static char names[MAX_DEV][32];
static int ndev;

static int is_open(const char *name) {
	for (int i = 0; i < ndev; i++)
		if (fds[i] >= 0 && strcmp(names[i], name) == 0)
			return 1;
	return 0;
}

// Open every keyboard (letter keys) and every device with volume keys
// (laptop hotkey devices, the "Consumer Control" part of USB keyboards).
static void scan(void) {
	DIR *d = opendir("/dev/input");
	if (!d)
		return;
	struct dirent *e;
	while ((e = readdir(d)) && ndev < MAX_DEV) {
		if (strncmp(e->d_name, "event", 5) != 0 || is_open(e->d_name))
			continue;
		char path[300];
		snprintf(path, sizeof(path), "/dev/input/%s", e->d_name);
		int fd = open(path, O_RDONLY | O_NONBLOCK | O_CLOEXEC);
		if (fd < 0)
			continue;
		unsigned long keys[NBITS(KEY_MAX)] = {0};
		if (ioctl(fd, EVIOCGBIT(EV_KEY, sizeof(keys)), keys) < 0 ||
		    !((TEST_BIT(KEY_A, keys) && TEST_BIT(HELD_KEY, keys)) ||
		      TEST_BIT(KEY_VOLUMEUP, keys))) {
			close(fd);
			continue;
		}
		fds[ndev] = fd;
		snprintf(names[ndev], sizeof(names[ndev]), "%.31s", e->d_name);
		ndev++;
	}
	closedir(d);
}

// Is any of the given keys held on any keyboard? (-1 terminates the list.)
static int any_held(const int *codes) {
	for (int i = 0; i < ndev; i++) {
		if (fds[i] < 0)
			continue;
		unsigned long state[NBITS(KEY_MAX)] = {0};
		if (ioctl(fds[i], EVIOCGKEY(sizeof(state)), state) < 0)
			continue;
		for (const int *c = codes; *c >= 0; c++)
			if (TEST_BIT(*c, state))
				return 1;
	}
	return 0;
}

static int any_key_held(void) {
	for (int i = 0; i < ndev; i++) {
		if (fds[i] < 0)
			continue;
		unsigned long state[NBITS(KEY_MAX)] = {0};
		if (ioctl(fds[i], EVIOCGKEY(sizeof(state)), state) < 0)
			continue;
		for (unsigned j = 0; j < NBITS(KEY_MAX); j++)
			if (state[j])
				return 1;
	}
	return 0;
}

static void msleep(int ms) {
	struct timespec ts = { ms / 1000, (ms % 1000) * 1000000L };
	nanosleep(&ts, NULL);
}

static int cmd_watch(void) {
	static const int ctrl[] = { KEY_LEFTCTRL, KEY_RIGHTCTRL, -1 };
	static const int alt[] = { KEY_LEFTALT, KEY_RIGHTALT, -1 };
	for (;;) {
		scan();
		struct pollfd p[MAX_DEV];
		for (int i = 0; i < ndev; i++) {
			p[i].fd = fds[i];
			p[i].events = POLLIN;
			p[i].revents = 0;
		}
		// Wake every 2 s to pick up newly plugged keyboards.
		int r = poll(p, ndev, 2000);
		if (r <= 0)
			continue;
		for (int i = 0; i < ndev; i++) {
			if (fds[i] < 0 || !p[i].revents)
				continue;
			if (p[i].revents & (POLLERR | POLLHUP | POLLNVAL)) {
				close(fds[i]);
				fds[i] = -1;
				names[i][0] = 0;
				continue;
			}
			struct input_event ev[64];
			ssize_t n = read(fds[i], ev, sizeof(ev));
			if (n < 0) {
				if (errno == ENODEV) {
					close(fds[i]);
					fds[i] = -1;
					names[i][0] = 0;
				}
				continue;
			}
			for (unsigned k = 0; k < n / sizeof(ev[0]); k++) {
				if (ev[k].type != EV_KEY || ev[k].value == 0)
					continue;
				int code = ev[k].code, rep = ev[k].value == 2;
				const char *what = NULL;
				int ca = (code == HOT_KEY || code == KEY_UP || code == KEY_DOWN) &&
				         any_held(ctrl) && any_held(alt);
				if (code == HOT_KEY && !rep && ca)
					what = "menu";
				else if (code == KEY_VOLUMEUP || (code == KEY_UP && ca))
					what = "volup";
				else if (code == KEY_VOLUMEDOWN || (code == KEY_DOWN && ca))
					what = "voldown";
				else if (code == KEY_MUTE && !rep)
					what = "mute";
				if (what) {
					printf("%s\n", what);
					fflush(stdout);
				}
			}
		}
		// Compact the device list.
		int j = 0;
		for (int i = 0; i < ndev; i++) {
			if (fds[i] >= 0) {
				fds[j] = fds[i];
				memmove(names[j], names[i], sizeof(names[j]));
				j++;
			}
		}
		ndev = j;
	}
	return 0;   /* not reached */
}

int main(int argc, char **argv) {
	if (argc < 2) {
		fprintf(stderr, "usage: greenbox-keys held|wait-release|watch\n");
		return 2;
	}
	scan();
	if (strcmp(argv[1], "held") == 0) {
		static const int k[] = { HELD_KEY, -1 };
		int held = any_held(k);
		if (argc > 2 && strcmp(argv[2], "-v") == 0) {
			fprintf(stderr, "keyboards:");
			for (int i = 0; i < ndev; i++)
				fprintf(stderr, " %s", names[i]);
			fprintf(stderr, "; space %s\n", held ? "held" : "not held");
		}
		return held ? 0 : 1;
	}
	if (strcmp(argv[1], "wait-release") == 0) {
		for (int t = 0; t < 200 && any_key_held(); t++)
			msleep(50);
		msleep(100);
		tcflush(0, TCIFLUSH);
		return 0;
	}
	if (strcmp(argv[1], "watch") == 0)
		return cmd_watch();
	fprintf(stderr, "greenbox-keys: unknown command %s\n", argv[1]);
	return 2;
}
