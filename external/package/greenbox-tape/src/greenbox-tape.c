/* SPDX-License-Identifier: GPL-3.0-or-later */
/*
 * libgreenbox-tape: live cassette audio for an unmodified XRoar.
 *
 * Loaded into XRoar with LD_PRELOAD. XRoar reads and writes WAV cassettes
 * through ordinary stdio files (-load-tape FILE, -tape-write FILE). This
 * library intercepts fopen() for two special file names and hands XRoar a
 * virtual file (fopencookie) instead:
 *
 *   GREENBOX_TAPE_IN   reading it returns a WAV header followed by live audio
 *                  from the sound card input (a cassette player): CLOAD.
 *   GREENBOX_TAPE_OUT  what XRoar writes to it (only while the cassette motor
 *                  is on) is played on the sound card output: CSAVE.
 *
 * Every other file is opened normally. XRoar's own WAV code does all the
 * decoding and encoding, so the emulator needs no changes.
 *
 * Environment:
 *   GREENBOX_TAPE_IN, GREENBOX_TAPE_OUT  the special file names (unset = off)
 *   GREENBOX_TAPE_IN_DEV             ALSA capture device  [default]
 *   GREENBOX_TAPE_OUT_DEV            ALSA playback device [default]
 *   GREENBOX_TAPE_IN_RATE            capture rate in Hz   [44100]
 *   GREENBOX_TAPE_SAVE               also save everything CSAVE writes to this
 *                                WAV file (created on the first CSAVE)
 *   GREENBOX_TAPE_LOG                append diagnostics to this file
 *   GREENBOX_TAPE_DEBUG_IN           (testing) append a raw copy of the input
 *                                audio handed to XRoar to this file
 */

#define _GNU_SOURCE
/* Both fopen and fopen64 are defined below, so the 64-bit offset renaming
 * (fopen -> fopen64) must not apply here. off64_t comes from _GNU_SOURCE. */
#undef _FILE_OFFSET_BITS
#include <alsa/asoundlib.h>
#include <dlfcn.h>
#include <errno.h>
#include <fcntl.h>
#include <pthread.h>
#include <stdarg.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/mman.h>
#include <sys/types.h>
#include <time.h>
#include <unistd.h>

#define HDR_MAX 512
/* Size of the data chunk claimed for live input (about 6 hours). */
#define IN_DATA_BYTES 0x7ffff000u

struct ct {
	FILE *f;
	int writing;
	int dummy_fd;		/* empty file, for XRoar's fileno()+fstat() size check */
	off64_t pos;		/* position in the virtual file */
	snd_pcm_t *pcm;

	/* reading */
	unsigned in_rate;
	unsigned char in_hdr[44];
	unsigned char ibuf[8192];
	size_t ib_off, ib_len;
	int in_failed;
	int stalled;		/* input gave nothing last time */
	pthread_t cap_tid;
	pthread_mutex_t cap_lock;
	pthread_cond_t cap_cond;
	int cap_running, cap_quit;
	int16_t *cring;		/* captured audio not yet read by XRoar */
	size_t cr_size, cr_head, cr_count;
	double cap_last, last_read;
	unsigned long long frames_in, silence_in;

	/* writing */
	unsigned char hdr[HDR_MAX];
	size_t hdr_len;
	off64_t data_off;	/* -1 until the header's data chunk is seen */
	off64_t data_end;
	unsigned w_rate, w_channels, w_bits, frame_bytes;
	unsigned char partial[8];
	size_t partial_len;
	int out_failed;
	unsigned underruns;
	unsigned long long frames_out;
	int save_fd;
	int save_failed;
	unsigned long long save_bytes;

	/* Gate: XRoar writes the cassette port whenever the motor is on, CLOAD
	 * included. Only a changing signal (CSAVE) is played and saved. */
	int gate_open;
	int have_ref, ref;
	unsigned char *ring;	/* last 0.5 s before the signal starts */
	size_t ring_frames, ring_head, ring_count;
	unsigned char last_frame[8];
};

#define MAX_CT 8
static struct ct *cts[MAX_CT];

static FILE *(*real_fopen)(const char *, const char *);
static FILE *(*real_fopen64)(const char *, const char *);
static int (*real_fileno)(FILE *);

static void logmsg(const char *fmt, ...) {
	const char *path = getenv("GREENBOX_TAPE_LOG");
	if (!path || !*path)
		return;
	int fd = open(path, O_WRONLY | O_CREAT | O_APPEND | O_CLOEXEC, 0644);
	if (fd < 0)
		return;
	char buf[512];
	struct timespec ts;
	clock_gettime(CLOCK_MONOTONIC, &ts);
	int n = snprintf(buf, sizeof(buf), "[%5ld.%03ld] greenbox-tape: ", (long)ts.tv_sec, ts.tv_nsec / 1000000);
	va_list ap;
	va_start(ap, fmt);
	n += vsnprintf(buf + n, sizeof(buf) - n, fmt, ap);
	va_end(ap);
	if (n > (int)sizeof(buf) - 2)
		n = sizeof(buf) - 2;
	buf[n++] = '\n';
	if (write(fd, buf, n) < 0) { /* nothing to do */ }
	close(fd);
}

static const char *env_or(const char *name, const char *def) {
	const char *v = getenv(name);
	return (v && *v) ? v : def;
}

static void put16(unsigned char *p, unsigned v) { p[0] = v; p[1] = v >> 8; }
static void put32(unsigned char *p, uint32_t v) { p[0] = v; p[1] = v >> 8; p[2] = v >> 16; p[3] = v >> 24; }
static unsigned get16(const unsigned char *p) { return p[0] | (p[1] << 8); }
static uint32_t get32(const unsigned char *p) { return p[0] | (p[1] << 8) | (p[2] << 16) | ((uint32_t)p[3] << 24); }

/* - - - reading: live input - - -
 *
 * A thread reads the sound card continuously into a ring buffer, so the
 * card never overruns however irregularly XRoar reads: XRoar only reads
 * while the motor is on, and while waiting for a signal it takes a
 * 500 ms pulse of silence at a time. */

#define RING_SECONDS 4

static double now_s(void) {
	struct timespec ts;
	clock_gettime(CLOCK_MONOTONIC, &ts);
	return ts.tv_sec + ts.tv_nsec / 1e9;
}

static void *capture_thread(void *arg) {
	struct ct *c = arg;
	int16_t buf[2048];
	while (!c->cap_quit) {
		/* Poll, so the thread can always be stopped (an input that
		 * delivers nothing would otherwise block it for good). */
		if (snd_pcm_wait(c->pcm, 100) == 0)
			continue;
		snd_pcm_sframes_t got = snd_pcm_readi(c->pcm, buf, 1024);
		if (got == -EAGAIN)
			continue;
		if (got < 0) {
			if (snd_pcm_recover(c->pcm, got, 1) < 0) {
				logmsg("capture failed: %s", snd_strerror(got));
				usleep(100000);
			}
			continue;
		}
		pthread_mutex_lock(&c->cap_lock);
		for (snd_pcm_sframes_t i = 0; i < got; i++) {
			c->cring[c->cr_head] = buf[i];
			c->cr_head = (c->cr_head + 1) % c->cr_size;
			if (c->cr_count < c->cr_size)
				c->cr_count++;
		}
		if (got > 0)
			c->cap_last = now_s();
		pthread_cond_signal(&c->cap_cond);
		pthread_mutex_unlock(&c->cap_lock);
	}
	return NULL;
}

static int open_capture(struct ct *c) {
	const char *dev = env_or("GREENBOX_TAPE_IN_DEV", "default");
	int err = snd_pcm_open(&c->pcm, dev, SND_PCM_STREAM_CAPTURE, SND_PCM_NONBLOCK);
	if (err < 0) {
		logmsg("cannot open capture device %s: %s", dev, snd_strerror(err));
		c->pcm = NULL;
		return -1;
	}
	err = snd_pcm_set_params(c->pcm, SND_PCM_FORMAT_S16_LE, SND_PCM_ACCESS_RW_INTERLEAVED,
				 1, c->in_rate, 1, 200000);
	if (err < 0) {
		logmsg("cannot set capture parameters on %s: %s", dev, snd_strerror(err));
		snd_pcm_close(c->pcm);
		c->pcm = NULL;
		return -1;
	}
	c->cr_size = c->in_rate * RING_SECONDS;
	c->cring = malloc(c->cr_size * sizeof(*c->cring));
	if (!c->cring) {
		snd_pcm_close(c->pcm);
		c->pcm = NULL;
		return -1;
	}
	pthread_mutex_init(&c->cap_lock, NULL);
	pthread_cond_init(&c->cap_cond, NULL);
	c->cap_last = 0;
	c->last_read = now_s();
	if (pthread_create(&c->cap_tid, NULL, capture_thread, c) != 0) {
		logmsg("cannot start the capture thread");
		snd_pcm_close(c->pcm);
		c->pcm = NULL;
		return -1;
	}
	c->cap_running = 1;
	snd_pcm_start(c->pcm);
	logmsg("capturing from %s, %u Hz", dev, c->in_rate);
	return 0;
}

static void close_capture(struct ct *c) {
	if (!c->cap_running)
		return;
	c->cap_quit = 1;
	pthread_join(c->cap_tid, NULL);
	c->cap_running = 0;
	free(c->cring);
	c->cring = NULL;
}

static void feed_silence(struct ct *c) {
	size_t frames = c->in_rate / 100;	/* 10 ms */
	memset(c->ibuf, 0, frames * 2);
	c->ib_off = 0;
	c->ib_len = frames * 2;
	c->silence_in += frames;
}

/* Fill ibuf from the ring. Never keeps the emulator waiting long. */
static int capture_more(struct ct *c) {
	if (!c->pcm) {
		if (c->in_failed || open_capture(c) < 0) {
			c->in_failed = 1;
			return -1;
		}
	}
	double t = now_s();
	pthread_mutex_lock(&c->cap_lock);
	/* After a long pause (motor off), what piled up is stale: keep only
	 * the last 20 ms, like a cassette that kept playing unheard. */
	if (t - c->last_read > 1.0 && c->cr_count > c->in_rate / 50)
		c->cr_count = c->in_rate / 50;
	c->last_read = t;
	if (c->cr_count == 0 && t - c->cap_last < 0.2) {
		/* Audio is flowing: the next piece is due within a period. */
		struct timespec ts;
		clock_gettime(CLOCK_REALTIME, &ts);
		ts.tv_nsec += 50000000;
		if (ts.tv_nsec >= 1000000000) {
			ts.tv_sec++;
			ts.tv_nsec -= 1000000000;
		}
		pthread_cond_timedwait(&c->cap_cond, &c->cap_lock, &ts);
	}
	if (c->cr_count == 0) {
		pthread_mutex_unlock(&c->cap_lock);
		/* The input delivers nothing (no signal path): silence keeps
		 * XRoar going. */
		if (!c->stalled) {
			c->stalled = 1;
			logmsg("input delivers no audio; feeding silence");
		}
		feed_silence(c);
		return 0;
	}
	size_t n = c->cr_count, max = sizeof(c->ibuf) / 2;
	if (n > max)
		n = max;
	size_t tail = (c->cr_head + c->cr_size - c->cr_count) % c->cr_size;
	int16_t *out = (int16_t *)c->ibuf;
	for (size_t i = 0; i < n; i++) {
		int16_t v = c->cring[(tail + i) % c->cr_size];
		unsigned char *b = (unsigned char *)&out[i];
		b[0] = v & 0xff;	/* little-endian, as the WAV header says */
		b[1] = (v >> 8) & 0xff;
	}
	c->cr_count -= n;
	pthread_mutex_unlock(&c->cap_lock);
	if (c->stalled) {
		c->stalled = 0;
		logmsg("input delivers audio");
	}
	c->ib_off = 0;
	c->ib_len = n * 2;
	c->frames_in += n;
	return 0;
}

static ssize_t ct_read(void *cookie, char *buf, size_t n) {
	struct ct *c = cookie;
	if (c->writing)
		return 0;
	if (c->pos < 44) {
		/* Header bytes only, so a header read never waits for audio. */
		size_t k = 44 - c->pos;
		if (k > n)
			k = n;
		memcpy(buf, c->in_hdr + c->pos, k);
		c->pos += k;
		return k;
	}
	if (c->ib_off >= c->ib_len && capture_more(c) < 0)
		return 0;	/* end of tape */
	size_t k = c->ib_len - c->ib_off;
	if (k > n)
		k = n;
	memcpy(buf, c->ibuf + c->ib_off, k);
	c->ib_off += k;
	c->pos += k;
	/* GREENBOX_TAPE_DEBUG_IN: raw copy of what XRoar was given (testing). */
	const char *dbg = getenv("GREENBOX_TAPE_DEBUG_IN");
	if (dbg && *dbg) {
		int fd = open(dbg, O_WRONLY | O_CREAT | O_APPEND | O_CLOEXEC, 0644);
		if (fd >= 0) {
			if (write(fd, buf, k) < 0) { /* testing only */ }
			close(fd);
		}
	}
	return k;
}

/* - - - writing: live output - - - */

static int open_playback(struct ct *c) {
	const char *dev = env_or("GREENBOX_TAPE_OUT_DEV", "default");
	snd_pcm_format_t fmt = c->w_bits == 16 ? SND_PCM_FORMAT_S16_LE : SND_PCM_FORMAT_U8;
	int err = snd_pcm_open(&c->pcm, dev, SND_PCM_STREAM_PLAYBACK, SND_PCM_NONBLOCK);
	if (err < 0) {
		logmsg("cannot open playback device %s: %s", dev, snd_strerror(err));
		c->pcm = NULL;
		return -1;
	}
	err = snd_pcm_set_params(c->pcm, fmt, SND_PCM_ACCESS_RW_INTERLEAVED,
				 c->w_channels, c->w_rate, 1, 1000000);
	if (err < 0) {
		logmsg("cannot set playback parameters on %s: %s", dev, snd_strerror(err));
		snd_pcm_close(c->pcm);
		c->pcm = NULL;
		return -1;
	}
	/* Start playing once 300 ms are queued. XRoar produces the signal in
	 * bursts and not always exactly in real time; a cushion avoids gaps
	 * (latency doesn't matter when recording to a cassette). */
	snd_pcm_sw_params_t *sw;
	snd_pcm_sw_params_alloca(&sw);
	if (snd_pcm_sw_params_current(c->pcm, sw) == 0) {
		snd_pcm_sw_params_set_start_threshold(c->pcm, sw, c->w_rate * 3 / 10);
		snd_pcm_sw_params(c->pcm, sw);
	}
	logmsg("playing to %s, %u Hz, %u-bit, %u channel(s)", dev, c->w_rate, c->w_bits, c->w_channels);
	return 0;
}

static void play_frames(struct ct *c, const unsigned char *p, size_t frames) {
	if (!c->pcm) {
		if (c->out_failed || open_playback(c) < 0) {
			c->out_failed = 1;
			return;
		}
	}
	while (frames > 0) {
		snd_pcm_sframes_t w = snd_pcm_writei(c->pcm, p, frames);
		if (w == -EAGAIN) {
			/* Buffer full: wait a little, but never hold up the
			 * emulator for long; drop the audio if it stays full. */
			if (snd_pcm_wait(c->pcm, 50) <= 0)
				return;
			continue;
		}
		if (w == -EPIPE)
			c->underruns++;
		if (w < 0) {
			/* Underrun after the motor was off: just carry on. */
			if (snd_pcm_recover(c->pcm, w, 1) < 0) {
				logmsg("playback failed: %s", snd_strerror(w));
				return;
			}
			continue;
		}
		p += w * c->frame_bytes;
		frames -= w;
		c->frames_out += w;
	}
}

/* The saved copy: our own WAV file in XRoar's format, holding only what
 * passed the gate. Created on the first CSAVE. */
static void save_append(struct ct *c, const unsigned char *p, size_t n) {
	const char *path = getenv("GREENBOX_TAPE_SAVE");
	if (!path || !*path || c->save_failed)
		return;
	if (c->save_fd < 0) {
		c->save_fd = open(path, O_WRONLY | O_CREAT | O_TRUNC | O_CLOEXEC, 0644);
		if (c->save_fd < 0) {
			logmsg("cannot create %s: %s", path, strerror(errno));
			c->save_failed = 1;
			return;
		}
		unsigned char h[44];
		memcpy(h, "RIFF", 4);
		put32(h + 4, 36);
		memcpy(h + 8, "WAVEfmt ", 8);
		put32(h + 16, 16);
		put16(h + 20, 1);
		put16(h + 22, c->w_channels);
		put32(h + 24, c->w_rate);
		put32(h + 28, c->w_rate * c->frame_bytes);
		put16(h + 32, c->frame_bytes);
		put16(h + 34, c->w_bits);
		memcpy(h + 36, "data", 4);
		put32(h + 40, 0);
		if (write(c->save_fd, h, 44) != 44) {
			logmsg("writing %s: %s", path, strerror(errno));
			c->save_failed = 1;
			return;
		}
		c->save_bytes = 0;
		logmsg("saving to %s", path);
	}
	if (write(c->save_fd, p, n) != (ssize_t)n) {
		logmsg("writing %s: %s", path, strerror(errno));
		c->save_failed = 1;
		return;
	}
	c->save_bytes += n;
}

/* End of a CSAVE (motor off): fix the sizes and make it safe on the stick. */
static void save_sync(struct ct *c) {
	if (c->save_fd < 0 || c->save_failed)
		return;
	unsigned char b[4];
	uint32_t data = c->save_bytes;
	put32(b, data + 36);
	if (pwrite(c->save_fd, b, 4, 4) < 0)
		return;
	put32(b, data);
	if (pwrite(c->save_fd, b, 4, 40) < 0)
		return;
	fsync(c->save_fd);
}

/* After the motor stops: 300 ms of the last level, so the end of the
 * block is played out completely before the output runs dry. */
static void play_tail(struct ct *c) {
	size_t fb = c->frame_bytes, frames = c->w_rate * 3 / 10;
	unsigned char *pad = malloc(frames * fb);
	if (!pad)
		return;
	for (size_t i = 0; i < frames; i++)
		memcpy(pad + i * fb, c->last_frame, fb);
	play_frames(c, pad, frames);
	free(pad);
}

static void out_frames(struct ct *c, const unsigned char *p, size_t frames) {
	if (!frames)
		return;
	play_frames(c, p, frames);
	save_append(c, p, frames * c->frame_bytes);
	memcpy(c->last_frame, p + (frames - 1) * c->frame_bytes, c->frame_bytes);
}

static int frame_level(struct ct *c, const unsigned char *f) {
	return c->w_bits == 16 ? (int)(int8_t)f[1] + 128 : f[0];
}

static void gate_close(struct ct *c) {
	c->gate_open = 0;
	c->have_ref = 0;
	c->ring_head = c->ring_count = 0;
}

static void gate(struct ct *c, const unsigned char *p, size_t frames) {
	size_t fb = c->frame_bytes;
	if (c->gate_open) {
		out_frames(c, p, frames);
		return;
	}
	if (!c->ring) {
		c->ring_frames = c->w_rate / 2;
		c->ring = malloc(c->ring_frames * fb);
		if (!c->ring)
			return;
	}
	for (size_t i = 0; i < frames; i++) {
		const unsigned char *f = p + i * fb;
		int v = frame_level(c, f);
		if (!c->have_ref) {
			c->ref = v;
			c->have_ref = 1;
		}
		if (v - c->ref > 8 || c->ref - v > 8) {
			/* The signal starts: the quiet half second before it
			 * first (the pause before a block's leader), then on. */
			c->gate_open = 1;
			size_t start = (c->ring_head + c->ring_frames - c->ring_count) % c->ring_frames;
			size_t first = c->ring_frames - start;
			if (first > c->ring_count)
				first = c->ring_count;
			out_frames(c, c->ring + start * fb, first);
			out_frames(c, c->ring, c->ring_count - first);
			c->ring_count = 0;
			out_frames(c, f, frames - i);
			return;
		}
		memcpy(c->ring + c->ring_head * fb, f, fb);
		c->ring_head = (c->ring_head + 1) % c->ring_frames;
		if (c->ring_count < c->ring_frames)
			c->ring_count++;
	}
}

/* Audio data, in order, as XRoar appends it to the data chunk. */
static void emit(struct ct *c, const unsigned char *p, size_t n) {
	if (c->frame_bytes == 0)
		return;
	while (c->partial_len > 0 && n > 0) {
		c->partial[c->partial_len++] = *p++;
		n--;
		if (c->partial_len == c->frame_bytes) {
			gate(c, c->partial, 1);
			c->partial_len = 0;
		}
	}
	size_t frames = n / c->frame_bytes;
	if (frames)
		gate(c, p, frames);
	p += frames * c->frame_bytes;
	n -= frames * c->frame_bytes;
	memcpy(c->partial, p, n);
	c->partial_len = n;
}

/* Find the format and the start of the data chunk in the header so far. */
static void parse_header(struct ct *c) {
	if (c->hdr_len < 12 || memcmp(c->hdr, "RIFF", 4) || memcmp(c->hdr + 8, "WAVE", 4))
		return;
	size_t off = 12;
	while (off + 8 <= c->hdr_len) {
		uint32_t len = get32(c->hdr + off + 4);
		if (!memcmp(c->hdr + off, "fmt ", 4) && off + 8 + 16 <= c->hdr_len) {
			c->w_channels = get16(c->hdr + off + 10);
			c->w_rate = get32(c->hdr + off + 12);
			c->w_bits = get16(c->hdr + off + 22);
		} else if (!memcmp(c->hdr + off, "data", 4)) {
			c->data_off = off + 8;
			c->data_end = c->data_off;
			if (c->w_channels < 1 || c->w_channels > 2 || (c->w_bits != 8 && c->w_bits != 16) || !c->w_rate) {
				logmsg("unsupported tape format: %u Hz, %u-bit, %u ch", c->w_rate, c->w_bits, c->w_channels);
				c->frame_bytes = 0;
			} else {
				c->frame_bytes = c->w_channels * (c->w_bits / 8);
			}
			return;
		}
		off += 8 + len + (len & 1);
	}
}

static ssize_t ct_write(void *cookie, const char *cbuf, size_t n) {
	struct ct *c = cookie;
	const unsigned char *buf = (const unsigned char *)cbuf;
	size_t total = n;
	if (!c->writing)
		return 0;
	while (n > 0) {
		if (c->data_off < 0) {
			/* Still in the header: keep it, look for the data chunk. */
			if (c->pos >= HDR_MAX) {
				c->pos += n;	/* not a WAV we understand; drop it */
				break;
			}
			size_t k = HDR_MAX - c->pos;
			if (k > n)
				k = n;
			memcpy(c->hdr + c->pos, buf, k);
			c->pos += k;
			if ((size_t)c->pos > c->hdr_len)
				c->hdr_len = c->pos;
			buf += k;
			n -= k;
			parse_header(c);
			if (c->data_off >= 0 && c->pos > c->data_off) {
				/* Audio that arrived together with the header. */
				emit(c, c->hdr + c->data_off, c->pos - c->data_off);
				c->data_end = c->pos;
			}
			continue;
		}
		off64_t end = c->pos + n;
		if (c->pos < c->data_off) {
			/* XRoar updating the header's sizes: it does this when the
			 * motor stops (the RIFF size at offset 4 comes last). */
			if (c->pos == 4) {
				if (c->gate_open) {
					save_sync(c);
					play_tail(c);
					logmsg("motor off: %llu frames played so far, %u restarts after pauses",
					       c->frames_out, c->underruns);
				}
				gate_close(c);
			}
		} else if (end > c->data_end) {
			/* New audio beyond what was already written. */
			off64_t from = c->pos > c->data_end ? c->pos : c->data_end;
			emit(c, buf + (from - c->pos), end - from);
			c->data_end = end;
		}
		c->pos = end;
		break;
	}
	return total;
}

/* - - - common - - - */

static int ct_seek(void *cookie, off64_t *off, int whence) {
	struct ct *c = cookie;
	off64_t size;
	if (c->writing)
		size = c->data_off >= 0 ? (c->data_end > (off64_t)c->hdr_len ? c->data_end : (off64_t)c->hdr_len) : (off64_t)c->hdr_len;
	else
		size = 44 + (off64_t)IN_DATA_BYTES;
	off64_t np;
	switch (whence) {
	case SEEK_SET: np = *off; break;
	case SEEK_CUR: np = c->pos + *off; break;
	case SEEK_END: np = size + *off; break;
	default: errno = EINVAL; return -1;
	}
	if (np < 0) {
		errno = EINVAL;
		return -1;
	}
	c->pos = np;
	*off = np;
	return 0;
}

static int ct_close(void *cookie) {
	struct ct *c = cookie;
	for (int i = 0; i < MAX_CT; i++)
		if (cts[i] == c)
			cts[i] = NULL;
	if (!c->writing)
		close_capture(c);
	if (c->pcm)
		snd_pcm_close(c->pcm);
	if (c->save_fd >= 0) {
		save_sync(c);
		close(c->save_fd);
	}
	free(c->ring);
	if (c->dummy_fd >= 0)
		close(c->dummy_fd);
	if (c->writing)
		logmsg("closed output tape");
	else
		logmsg("closed input tape: %llu frames of audio read, %llu of silence fed", c->frames_in, c->silence_in);
	free(c);
	return 0;
}

static FILE *open_ct(int writing) {
	struct ct *c = calloc(1, sizeof(*c));
	if (!c)
		return NULL;
	c->writing = writing;
	c->save_fd = -1;
	c->data_off = -1;
	c->dummy_fd = memfd_create("greenbox-tape", MFD_CLOEXEC);
	if (!writing) {
		c->in_rate = atoi(env_or("GREENBOX_TAPE_IN_RATE", "44100"));
		if (c->in_rate < 8000 || c->in_rate > 192000)
			c->in_rate = 44100;
		unsigned char *h = c->in_hdr;
		memcpy(h, "RIFF", 4);
		put32(h + 4, IN_DATA_BYTES + 36);
		memcpy(h + 8, "WAVEfmt ", 8);
		put32(h + 16, 16);
		put16(h + 20, 1);		/* PCM */
		put16(h + 22, 1);		/* mono */
		put32(h + 24, c->in_rate);
		put32(h + 28, c->in_rate * 2);
		put16(h + 32, 2);
		put16(h + 34, 16);
		memcpy(h + 36, "data", 4);
		put32(h + 40, IN_DATA_BYTES);
	}
	cookie_io_functions_t io = { .read = ct_read, .write = ct_write, .seek = ct_seek, .close = ct_close };
	c->f = fopencookie(c, writing ? "w+" : "r", io);
	if (!c->f) {
		if (c->dummy_fd >= 0)
			close(c->dummy_fd);
		free(c);
		return NULL;
	}
	/* Small buffers: XRoar's tape data reaches the sound card promptly. */
	setvbuf(c->f, NULL, _IOFBF, writing ? 512 : 1024);
	for (int i = 0; i < MAX_CT; i++) {
		if (!cts[i]) {
			cts[i] = c;
			break;
		}
	}
	logmsg("opened %s tape", writing ? "output (CSAVE)" : "input (CLOAD)");
	return c->f;
}

static FILE *maybe_ct(const char *path) {
	if (!path)
		return NULL;
	const char *in = getenv("GREENBOX_TAPE_IN");
	const char *out = getenv("GREENBOX_TAPE_OUT");
	if (in && *in && strcmp(path, in) == 0)
		return open_ct(0);
	if (out && *out && strcmp(path, out) == 0)
		return open_ct(1);
	return NULL;
}

static int is_special(const char *path) {
	const char *in = getenv("GREENBOX_TAPE_IN");
	const char *out = getenv("GREENBOX_TAPE_OUT");
	return path && ((in && *in && !strcmp(path, in)) || (out && *out && !strcmp(path, out)));
}

FILE *fopen(const char *path, const char *mode) {
	if (is_special(path))
		return maybe_ct(path);
	if (!real_fopen)
		real_fopen = dlsym(RTLD_NEXT, "fopen");
	return real_fopen(path, mode);
}

FILE *fopen64(const char *path, const char *mode) {
	if (is_special(path))
		return maybe_ct(path);
	if (!real_fopen64)
		real_fopen64 = dlsym(RTLD_NEXT, "fopen64");
	return real_fopen64(path, mode);
}

int fileno(FILE *f) {
	for (int i = 0; i < MAX_CT; i++)
		if (cts[i] && cts[i]->f == f)
			return cts[i]->dummy_fd;
	if (!real_fileno)
		real_fileno = dlsym(RTLD_NEXT, "fileno");
	return real_fileno(f);
}
