/* SPDX-License-Identifier: GPL-3.0-or-later */
/*
 * libgreenbox-print: immediate printing for an unmodified XRoar.
 *
 * XRoar writes printed characters to its printer pipe (-lp-pipe) through
 * stdio, which holds them back until 4 KB have collected or the emulator
 * stops. Loaded with LD_PRELOAD, this makes pipes opened for writing
 * unbuffered, so each character reaches the serial port as it is printed.
 */

#define _GNU_SOURCE
#include <dlfcn.h>
#include <stdio.h>

FILE *popen(const char *command, const char *mode) {
	static FILE *(*real_popen)(const char *, const char *);
	if (!real_popen)
		real_popen = dlsym(RTLD_NEXT, "popen");
	if (!real_popen)
		return NULL;
	FILE *f = real_popen(command, mode);
	if (f && mode[0] == 'w')
		setvbuf(f, NULL, _IONBF, 0);
	return f;
}
