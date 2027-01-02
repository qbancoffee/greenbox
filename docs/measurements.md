# Measurements

Phase 1 baseline, measured 2026-12-25 in QEMU (q35, KVM, 2 vCPUs,
512 MB RAM, `-vga std` → bochs-drm, intel-hda) on a 32-core Ubuntu 24.04
host. These are **QEMU numbers**. Physical hardware is a Phase 2 task.
KVM runs guest code at near-native speed, so CPU-bound results should be
close to what a similar real PC would show.

The sections are in the order the work was done; later sections
supersede earlier numbers. Current configuration (end of 2026-12-27):
Mesa llvmpipe plus the i915, crocus, iris, r300, r600, radeonsi, nouveau,
svga and virgl drivers; every GPU kernel driver as a module, with all
Intel, AMD and NVIDIA firmware; read-only SquashFS root (211 MB) under a
tmpfs overlay; ISO 227 MB, USB image 512 MB. See the last sections, and
`project-report.md` for the overview.

## SquashFS root (2026-12-26)

| Metric | SquashFS root | RAM initramfs (before) |
|---|---|---|
| Files GRUB loads | bzImage 13 MB + initrd 1.4 MB | bzImage 61 MB |
| System image (`boot/rootfs.sqfs`, zstd -19, 256K blocks) | 77 MB, read on demand | (inside bzImage) |
| Hybrid ISO | 93 MB | 93 MB |
| RAM in use, emulator running (`free` used + shared) | **~81 MB** ✅ (target 128 MB) | ~228 MB |
| Page cache from the medium (reclaimable) | ~185 MB | — |
| Emulator launched, stick UEFI / BIOS (QEMU) | 2.01 s / 1.92 s | 1.86 s |
| Emulator launched, ISO as CD (QEMU, no ROMs: minus the 10 s message) | ~1.5 s | — |

**ThinkPad T430 (i5-3320M, BIOS/CSM, USB 2.0 stick), 2026-12-26:** emulator
launched at **3.72 s** after the kernel started; RAM used 118 MB + 18 MB
shared of 7.6 GB. The stick appears on the USB bus at 2.19 s and as `sdb1`
at 2.30 s, so USB enumeration is most of the time; the system image itself
adds well under a second.

The initrd finds the stick after about 0.5 s of USB enumeration in QEMU.
On real hardware, booting should get faster, not slower. GRUB reads 14 MB
instead of 61 MB through the firmware's slow USB/CD routines. Linux then
reads only the parts of the system it uses, with its own much faster
drivers. That has not been measured on real hardware yet.

## Phase 2 GPU support (2026-12-26)

| Metric | Phase 2 GPU build | Phase 1 (llvmpipe only) |
|---|---|---|
| Hybrid ISO | **93 MB** (target ≤ 100 MB ✅, little headroom left) | 54 MB |
| bzImage (kernel + initramfs) | 61 MB | 52 MB |
| libLLVM / libgallium (uncompressed, in RAM) | 95 MB / 29 MB | 69 MB / 17.5 MB |
| RAM with emulator running (`free` used + shmem) | ~228 MB | ~180 MB |
| Emulator launched, stick, UEFI, `-vga std` | 1.86 s | 1.67 s |
| XRoar CPU, virgl hardware driver vs llvmpipe (QEMU) | ~10–15 % vs ~60–68 % | — |

(Superseded by the SquashFS root above, which now holds these modules and
the firmware.) Putting the GPU modules (31 MB) in `gpu.sqfs` instead of the initramfs
saved that much RAM on every machine. With the QEMU-emulated Radeon 7000
(`-device ati-vga,model=rv100`), `greenbox-gpu` found the chip, mounted
`gpu.sqfs` from the stick (or from the CD via `/proc/partitions`), loaded
only `radeon`, and XRoar started at 3.8 s. Most of the delay is the
emulated chip failing radeon's CP ring test (a 1.4 s timeout) that real
hardware passes. Real AMD/NVIDIA hardware is untested.

## Emulation speed

How long XRoar takes to emulate 10 seconds of CoCo time (`-timeout 10`),
full-screen at 1280×800:

| Configuration | Real time | Verdict |
|---|---|---|
| **llvmpipe (current)** | **10.4 s** (including ~0.4 s start-up) | ✅ real-time |
| softpipe (earlier) | 144 s | ❌ ~14× too slow |
| softpipe, audio off | 141 s | ❌ |
| no video (`-ui null -vo null`), audio on | 10.0 s | ✅ |

Changing XRoar's own video settings (`-ccr none`, `-gl-filter nearest`,
vsync off) made no difference with softpipe. SDL's software renderer was
even slower (41 s per 2 emulated seconds). So the slowdown was entirely
in Mesa's softpipe drawing each frame (~230 ms per frame), not in XRoar.

With llvmpipe, XRoar uses about 1.2 cores' worth of CPU, spread over
llvmpipe's threads, and idles between frames.

## Size

| Metric | llvmpipe (current) | softpipe (earlier) | Target |
|---|---|---|---|
| Hybrid ISO | **54 MB** | 26 MB | 30–100 MB ✅ |
| USB stick image | 256 MB (FAT32, mostly free space for user data) | same | — |
| bzImage (kernel + embedded initramfs) | 52 MB | 23.8 MB | — |
| Largest items | libLLVM 69 MB, libgallium 17.5 MB (uncompressed) | libgallium 17 MB | — |

Earlier trimming took the first build from a 44 MB to a 26 MB ISO. It
removed the amdgpu, radeon and nouveau modules (31 MB), the i915 GuC/HuC
firmware (27 MB) and the udev hwdb (11 MB).

## Boot time

Kernel uptime is recorded by `greenbox-session` in `/run/greenbox-boot-time`.

| Boot path | Emulator launched (llvmpipe) | (softpipe) |
|---|---|---|
| Single USB stick, UEFI | 1.67 s | 1.49 s |
| Single USB stick, BIOS | 1.69 s | 1.53 s |
| ISO as CD, BIOS / UEFI | — | 1.28 s / 1.41 s |

The bigger initramfs costs about 0.2 s of decompression. That's still
well inside the "< 5 s from bootloader to interactive" target in QEMU. On
real hardware, reading the 52 MB kernel from slow USB 2.0 will add more.
That is one reason to move to a SquashFS root in Phase 2.

## Memory (with the emulator running)

| Metric | llvmpipe (current) | softpipe (earlier) | Target |
|---|---|---|---|
| Process memory (`free`, used) | 60 MB | ~165 MB | |
| Initramfs (shmem) | 121 MB | 50 MB | |
| **Total** | **~180 MB** | ~215 MB | < 128 MB ❌ |
| XRoar anonymous memory | 36 MB | 145 MB | |
| XRoar with `-ui null` | 0.5 MB | 0.5 MB | |

**Finding:** the emulator itself is tiny. Memory goes to the graphics
stack: libLLVM (69 MB) and Mesa sit in the RAM-based root filesystem.
Phase 2 options, in order of preference:

1. A **SquashFS root** read from the boot medium instead of a RAM
   initramfs. Library pages are then loaded on demand, so libLLVM's 69 MB
   mostly stops counting against RAM.
2. A small XRoar video module that draws straight to KMS dumb buffers
   with no EGL, Mesa or LLVM. That removes about 90 MB, but means
   patching XRoar.
3. Build LLVM with only the X86 target, which shrinks libLLVM.

## Not yet measured

Audio latency, input latency, emulator speed on low-end hardware (older
dual-cores), and hardware compatibility all need physical machines
(Phase 2). Byte-for-byte reproducibility (`BR2_REPRODUCIBLE` is set) has
not been checked with a second build yet.

## DriveWire over USB serial (2026-12-26)

XRoar's Becker port is bridged to a USB serial adapter by socat
(`greenbox-drivewire`). In QEMU (emulated FTDI adapter, test DW3 server),
HDB-DOS read the directory and `SAVE"A"` wrote `A.BAS` to the server's
image. On real hardware it was confirmed working against a DriveWire 4
server over a USB serial adapter and a null-modem cable, at 115200 baud
with a CoCo 2.

## USB gamepads (2026-12-26)

Tested in QEMU with a virtual Xbox 360 pad created through uinput after
XRoar had started (hotplug). BASIC `JOYSTK(0);JOYSTK(1);PEEK(65280)` on the
right port: centred 31 31 255; left stick left/down 0 63; A button 254 (fire
pressed). The d-pad is ignored by stock XRoar on recognised game
controllers (a d-pad patch was tried, then removed to keep XRoar stock). Real hardware: a PDP
Xbox One wired controller works (xpad driver, left stick + A button). The right analogue
stick does not move the port, as intended. 
## Settings menu (2026-12-26)

Ctrl+Alt+O confirmed on real hardware (Dell Latitude 7290): menu opens
repeatedly, including after Ctrl+R resets, and switching to a CoCo 3 works.
Holding Space at power-on was not detected on that laptop's built-in
keyboard (`greenbox-keys held -v`: AT keyboard found, Space not held).

## Installer (2026-12-26, QEMU)

| Test | Result |
|---|---|
| Install onto a 2 GB SATA disk that had a GPT layout | 2.6 s; MBR + FAT32 GBOXDATA, ROMs/disks/settings copied, UEFI entry first in BootOrder |
| Boot the SATA disk alone, UEFI / BIOS | emulator at 1.64 s / 1.62 s (stick: ~2.0 s) |
| Boot the disk with the stick also plugged in, UEFI / BIOS | disk's own copy used (greenbox.uuid) |
| Boot the stick with an installed disk present | stick's copy used; disk listed as "already has CoCo" |
| Update an installed disk | system files replaced, ROMs and disks kept |
| Install onto NVMe; boot it, UEFI / BIOS | works (nvme0n1p1) |
| Menu flow (list, warning, ERASE, copy, done) | screenshots checked |

Not yet tested on real hardware.

## T430 speed and volume (2026-12-26)

Games ran at about half speed on the ThinkPad T430. The kernel's default
cpufreq governor was "userspace"; with the performance default the log
shows intel_cpufreq/performance and all cores at 3.1-3.2 GHz (range
1.2-3.3 GHz), and games run at full speed. Thread CPU use with the
emulator running (BASIC prompt, llvmpipe, HD 4000 not used by Mesa):
xroar 9%, llvmpipe-0..3 about 61% each, so drawing the picture costs about
2.4 cores while emulation costs under 0.1. Reducing that cost (rendering
at a lower resolution, fewer llvmpipe threads) is the obvious next speed
step for slower PCs.

Volume: GREENBOX_VOLUME=80 used to set Master and Speaker each to 80% of
their raw range (-12.75 dB each, about -25 dB in total), so the T430 was
barely audible and changing the value made little difference. Now output
stages sit at 0 dB and GREENBOX_VOLUME sets Master on the mapped scale
(80 = -5 dB, 50 = -17 dB, 100 = 0 dB).

The installer's "Update the system only" was confirmed on the T430.

## Volume keys (2026-12-26)

Confirmed on the ThinkPad T430: the laptop's volume buttons and
Ctrl+Alt+Up/Down change the volume while the emulator runs, and the new
default levels (output stages at 0 dB, GREENBOX_VOLUME on Master) are loud
enough.

## Import from USB stick (2026-12-26, QEMU)

Second USB stick, exFAT without a partition table: found by `greenbox-import
media`; scan listed `My Games/Sierra/kings quest.dsk`, `roms/coco3.rom`,
`tape.CAS` (skipped `notes.txt`), and marked an existing ROM as
"replaces". Menu checklist: unticked file not copied; file name with
spaces copied; imported disk offered under "Drive 0 disk". Source
unmounted afterwards.

## Profiles (2026-12-26, QEMU)

Saved a profile from the menu (CoCo 3 + "kings quest.dsk"): file written
with CRLF and quoted values. Changing settings afterwards shows
"Profile: kings quest (changed)". Loading a hand-written profile that sets
only two keys applies defaults for the rest; the cursor lands on "Save and
start" and XRoar restarts with -machine coco3 -load-fd0 the disk. Delete
removes only the profile file.

## Machine list / ROM names (2026-12-26, QEMU)

ROMs are loaded only under XRoar's own names. The user's ROM folder was
cleaned to those (duplicates and unsupported files moved aside). The
Computer menu lists all 16 XRoar machines and marked coco3p, deluxecoco,
dragonpro, mc10 and alice "ROM missing". Dragon 32 (d32.rom) booted.
XRoar rebuilt with --enable-mc10 (needs xroar-dirclean: Buildroot builds
without dependency tracking).

## MC-10 / Alice crash (2026-12-26)

XRoar 1.13.1 segfaults starting an MC-10 or Alice when built with
--disable-gdb-target: mc6801.c only sets the CPU's debug architecture
under WANT_GDB_TARGET, and mc10_finish() passes the NULL to
debug_target_new() -> xstrdup(NULL). Built with --enable-gdb-target
(the debugger only listens with -gdb), both boot to MICROCOLOR BASIC
1.0 in QEMU. A non-zero XRoar exit now opens the settings menu with the
reason (tested with SIGSEGV), instead of restarting it.

## Cassette through the sound card (2026-12-26, QEMU)

libgreenbox-tape (LD_PRELOAD into stock XRoar 1.13.1). CSAVE of
`10 PRINT 42 / 20 GOTO 10` on a CoCo 2B: QEMU's audio output (HDA, dmix,
recorded with -audiodev wav at 48 kHz) and GBOXDATA/tapes/csave-001.wav
both decode to the filename block, the program and the EOF block, all
checksums OK. The saved file survived killing QEMU without shutdown
(fsync at each motor-off). CLOAD: snd-aloop loopback as the cassette
card, csave-001.wav played into it with aplay after typing CLOAD:
"F", OK, LIST shows the program. CLOAD creates no save file.

Found on the way: XRoar drops the default disk cart when a tape is given
at start-up (session now names it); XRoar reads the tape once at start-up
and in 500 ms silent pulses while waiting, so a blocking or small-buffer
capture froze or overran it (now a capture thread with a ring); dmix
dropped the end of a block when the output ran dry at motor-off (300 ms
of the last level is played after it). QEMU's simulated key presses
need 250 ms holds for XRoar's keyboard scan.

Hardware (2026-12-26, user): many BASIC programs with CLOAD and several
machine-language programs with CLOADM loaded, both from a real cassette
player and from WAV files played on a separate computer. CSAVEM untested.

Hardware (2026-12-26, user): profiles, the update copying new ROMs, and
the MC-10 and Alice machines all work.

## NitrOS-9 on the stick (2026-12-27, QEMU)

greenbox-free-disks puts NitrOS-9 3.3.0 on GBOXDATA. Booted with DOS/BOOT:
CoCo 3 6809 L2 80d and 6309 L2 80d (coco3h), CoCo 2B L1 80d, Dragon 64 L1
80d (stops at its "Time ?" prompt): all reach NitrOS-9. Images built for
other emulators or hardware (e.g. 63EMU.DSK, _dw, _cocosdc) hang at Clock2
when booted from the floppy.

## HDB-DOS built from source (2026-12-27)

greenbox-hdbdos assembles hdbdw3bck.rom (CRC fe8245f8, HDB-DOS 1.5 from ToolShed
2.7.0; the older copy in the developer's ROM folder is c791d7cb) and
hdblba.rom with lwasm 4.26. Host test against a minimal Python DriveWire
server: DIR read LSN 307/308, SAVE"TEST" wrote the FAT and a TEST.BAS
directory entry. On the appliance (QEMU), with only bas13 + extbas11 on the
stick and -cart becker, XRoar shows "HDB-DOS 1.5 BECKER COCO 2" from
/usr/share/greenbox/roms.

## ECS LIVA (BAT-MINI): crocus (2026-12-27)

Celeron N2807 (2 cores, 1.58 GHz, 2.17 GHz burst), 2 GB, Bay Trail
graphics (8086:0f31, gen7), VGA at 1600x1200. Very sluggish: Mesa had no
crocus ("crocus: driver missing"), so llvmpipe drew every frame on the
CPU, with the governor already at performance. crocus added via
host-mesa3d's mesa_clc: SquashFS 81.5 -> 83.4 MB, ISO 95.6 MiB. QEMU
boot unchanged (llvmpipe). Speed on the LIVA not yet confirmed.

Side note: with the built-in HDB-DOS, a stick with no disk11.rom now gets
XRoar's fallback disk cart, HDB-DOS (Becker), instead of no disk system.

LIVA follow-up: the emulator runs fine with crocus. The installer found
no disk: the eMMC (ACPI 80860F14) never appeared (only mmc0, the SDIO
Wi-Fi on INT33BB). The kernel lacked X86_INTEL_LPSS (power/clocks of the
Bay Trail eMMC) and PINCTRL_BAYTRAIL (GPIOs the firmware uses to switch it
on); both are now on, plus PINCTRL_CHERRYVIEW. greenbox-log.txt has a new
"Storage" section (block devices, MMC cards, ACPI eMMC status). Retest on
the LIVA: confirmed, the installer found the eMMC and the LIVA boots and runs
from it.

## All GPU drivers and firmware (2026-12-27)

Added iris (Intel gen8+), xe, vboxvideo, hyperv_drm (+ Hyper-V keyboard and
mouse), udl, and all Intel (i915 + xe) and NVIDIA (incl. GSP) firmware;
i915 became a module. SquashFS 83 -> 211 MB, ISO 100 -> 227 MB, USB image
256 -> 512 MB (297 MB free for the user), initrd 1.3 MB (the i915 firmware
copy for the built-in driver is gone). QEMU: USB image (BIOS, UEFI) and ISO
as CD (BIOS, UEFI) boot to XRoar with sound; RAM in use 59-67 MB. GPU
drivers themselves need real hardware to test.

## Menu volume had no effect (2026-12-27)

greenbox-session loads greenbox.env as unexported shell variables, so greenbox-audio
(a separate program) never saw GREENBOX_VOLUME and always used its default of
80%. The cassette input settings (GREENBOX_TAPE, _CARD, _LEVEL) were lost the
same way, so the capture level was never set. greenbox-session now passes them
on. QEMU: GREENBOX_VOLUME=30 gives Master 30% (-28 dB) at start. No other
helper reads settings this way.

## HP ENVY m7 (2026-12-27)

HP ENVY m7 Notebook 80E6 (BIOS F.35), Core i7-6500U (Skylake), 16 GB,
UEFI. Intel HD 520 (8086:1916) drives the 1920x1080 eDP panel; an NVIDIA
GeForce 940M (GM108, 10de:1347, Optimus, no outputs) sits beside it.
i915 (module) loaded at 3.03 s with skl_dmc_ver1_27.bin; HD audio bound to
i915 at 3.10 s; session at 3.75 s, XRoar at 4.20 s. No "driver missing"
line from Mesa, so iris rendered: the first real-hardware iris test.
nouveau loaded for the 940M ("Cannot find any crtc": no outputs,
harmless). User report: works fine.

## Dell Inspiron 660 (2026-12-27)

Dell Inspiron 660 desktop (BIOS A09), Core i5-3330 (Ivy Bridge), 8 GB,
UEFI, Intel HD 2500 (8086:0152, crocus) on HDMI at 1920x1200. i915 at
2.14 s, HD audio bound at 2.40 s, session at 2.56 s, XRoar at 7.91 s. The
5.3 s gap: GREENBOX_DRIVEWIRE=auto waits up to 5 s for a USB serial adapter
(the adapter was plugged in about two minutes later), and the wait was
repeated on every emulator start. Now it waits once per boot (marker
/run/greenbox-drivewire.waited); QEMU: first start 2.82 -> 8.18 s as before,
a later call returns in 0.01 s. greenbox-diag printed "(no USB serial
adapters)" under an existing /dev/ttyUSB0 (ls failed on the unmatched
ttyACM* glob): fixed.

## Rename to GreenBox (2026-12-27)

Project renamed GreenBox: stick label GBOXDATA, greenbox.env /
GREENBOX_*, greenbox-* tools and packages, board/greenbox,
greenbox_x86_64_defconfig, images greenbox-usb.img / greenbox.iso,
hostname greenbox. GRUB had to be rebuilt (grub2-dirclean): its built-in
early config, which searches for the marker file, is compiled into
core.img and BOOTX64.EFI, and the BIOS stick stopped at the grub> prompt
until then (UEFI fell back to the drive it was loaded from). QEMU after
the rebuild: USB stick BIOS 2.01 s, UEFI 1.98 s; ISO BIOS/UEFI start
XRoar after the 10 s "no ROMs" notice, as before. Old stick (label
COCODATA, CRLF coco.env with COCO_VOLUME=30, an old-style profile),
BIOS: booted, greenbox.env written with no COCO_ names left, coco.env
kept as coco.env.old, profile converted, Master -28 dB (30 %).
Compatibility kept for installs made before the rename: the installer
recognises the COCODATA label and the old boot/coco-appliance marker, and
keeps that marker current, because the old GRUB boot code in the MBR
searches for it; the initrd still accepts coco.uuid=.

## AMD desktop: Radeon RX 7600 (2026-12-28)

Gigabyte B550M DS3H AC R2 (BIOS F3), Ryzen 5 5500F, 16 GB, legacy BIOS
boot (image from before the rename). amdgpu (Navi 33, 1002:7480) loaded at
5.70 s with its PSP/SMU/DMUB/VCN firmware, HDMI-A-1 at 2560x1080; session
6.98 s, XRoar 7.41 s. First real AMD GPU: picture fine.
No sound: card 0 = HDA ATI HDMI (pcm 3/7/8/9 only), card 1 = HD-Audio
Generic (ALC1220, pcm 0). ALSA's default (dmix on card 0 device 0) failed:
"unable to open slave", XRoar fell back to null audio. Fix:
greenbox-sound-out writes /etc/asound.conf at each emulator start (auto:
first analog output, else HDMI/DP with the jack control on, else the
first output; or GREENBOX_SOUND=CARD[,DEV]); a softvol "Master" when the
card has no Master/PCM control. Host test on a copy of this PC's
/proc/asound layout: auto -> Generic,0; HDMI only with a monitor on
pcm 7 -> HDMI,7 with softvol. QEMU (HDA card 0 + usb-audio card 1): auto
-> Intel,0, XRoar playing (RUNNING); GREENBOX_SOUND=Audio -> playback on
card 1, softvol Master created (USB card has no Master), volume keys
-5 -> -8 dB.
Retest with the GreenBox build (BIOS/CSM): auto -> Generic,0 (ALC1220
Analog); the HDMI outputs report no monitor audio. XRoar ALSA buffer
3 frags * 1024 frames (64 ms), Master 80 (-5.25 dB). Session 7.09 s,
XRoar 7.43 s. User report: sound through headphones.

## LIVA lag regression from the sound-output change (2026-12-28)

ECS LIVA, image with greenbox-sound-out: laggy again. greenbox-log.txt:
graphics fine (i915, VGA 1600x1200, no Mesa "driver missing"), sound
output PCH,0 (ALC282), but XRoar's ALSA buffer "2 frags * 6000
frames/frag = 12000 frames buffer (250ms)" instead of "3 frags * 1024 =
3072 (64ms)". The generated asound.conf defined its own dmix without
period settings; dmix then uses 125 ms periods. Fixed by routing to
ALSA's stock dmix:CARD=N,DEV=D (period_size 1024, periods 16, the same as
the card's default PCM). QEMU: card hw_params period_size 1024,
buffer_size 16384; playback RUNNING on the HDA card and on the USB card
(softvol path).
User report after the fix: the LIVA runs smoothly again ("worked like a
charm").

## Plain serial port (2026-12-28)

greenbox-serial replaces greenbox-drivewire (whose bridge was never
restarted when the port or speed changed). QEMU, simulated device on the
other end; LLIST/PRINT#-2 output and a BASIC echo program through the
Becker port:
- USB serial adapter (emulated FTDI): CoCo 2B, Dragon 64 (&HFF49/4A):
  printing and both directions work. MC-10: LLIST and LPRINT work.
- Built-in port /dev/ttyS0, CoCo 2B: works, no login prompt sent to it.
- CoCo 3 (6809 and 6309): two-way works; printing only with the six
  bytes POKEd at $A2C1 (XRoar's print hook needs BASIC in ROM).
- Deluxe CoCo: PRINT#-2 sent nothing; the two-way test was inconclusive
  (a key was lost while typing the program). Not investigated.
- DriveWire to plain serial in the menu: takes effect without a reboot.
- DriveWire: HDB-DOS sends its read request ($D2) as before.
Not yet tried on real hardware.

## The CoCo's built-in serial port (2026-12-28)

XRoar patch 0001 (src/serial_port.c): PIA1 PA1/PB0 timed by the emulated
clock <-> host serial device, 8N1.
Host tests, simulated cable (pty):
- ROM printing, real bit timing: CoCo 1, 2B, 3 at 600 baud; 2B and 3 at
  2400 (POKE 150,18). No helper program needed on the CoCo 3.
- DLOAD (Extended BASIC ROM, 1200 baud) against a small test server: whole
  download, every checksum right.
- 256 random bytes back to back in, then out again, by a 6809 test program
  timing its own bits: no errors at 1200 baud (2B NTSC/PAL, 3) and 9600
  (1, 2B, 3, 3 with 6309).
- Device removed and back: the emulator carries on and reconnects.
- Without -serial-port: printing through -lp-pipe as before.
Appliance in QEMU: printer on USB (CoCo 3) and on /dev/ttyS0 (2B); DLOAD
handshake; menu change DriveWire -> direct serial without a reboot; Becker mode
(2B, Dragon 64) and DriveWire unchanged.
Not tried: real hardware, Deluxe CoCo, real terminal programs, over 9600.
Printer check (terminal and printer modes merged into "direct serial"):
BASIC's ROM print routine sees the host port's CTS. With a switchable CTS:
nothing printed without it, printing starts when it comes on, pauses when it
goes off mid-line and resumes without loss (CoCo 1 16K, 2B, 3; BASIC
1.0-1.3). BASIC 1.0/1.1 send one character before checking, as their ROM
does. "-serial-port none" (serial off, DriveWire): LLIST waits.

Later the same day: the Becker choice was removed for the CoCo (and with it
GREENBOX_SERIAL_MODE); the machine alone decides, CoCo = direct serial,
others = Becker port.

## Automatic speed, and DriveWire over the CoCo's serial port (2026-12-28)

XRoar patch 0001 measures the program's speed from its pulses and sets the
host port to match; -serial-baud is gone. HDB-DOS hdbdw3cc1/cc2/cc3 replace
hdbdw3bck; no Becker port on the CoCo.

Host tests (pty; bytes read at the wrong speed count as errors):
- printing at 600, 1200, 2400 (CoCo 1 BASIC 1.0/1.1, 2B, 3); DLOAD handshake;
  random bytes echoed at 300, 1200, 2400, 4800, 9600: no errors.
- programs that only listen (300 to 9600): right from the third character.
- HDB-DOS SAVE/COPY: CoCo 1 38400, 2B 57600, 3 and 3/6309 115200, no
  checksum errors.

QEMU (emulated FTDI adapter): I/O errors in 6 of 16 DriveWire runs. The
emulator can pause between the CoCo's request and its wait for the answer, so
the answer seemed to come at once (0.07 ms) and its start was missed. Answers
now start at least 2 ms after the request: 0 of 16.

Real hardware: LLIST of a small BASIC program through the direct serial port
to a terminal program on another computer (600 baud, 8 bits, no parity, 2 stop
bits): listed correctly, no hang. DriveWire over this port with a
DriveWire 4 server: works on the CoCo 1, 2 and 3 (CoCo 3: loaded a game).

## The Dragon 64's built-in serial port (2026-12-28)

XRoar patch 0002 (src/serial_acia.c): a working 6551 at $FF04-$FF07, its
interrupt on the CPU's IRQ, connected to the host serial device. Not yet
tested on real hardware.

Host tests (pty):
- LLIST after POKE 1023,1: Dragon 64, Tano, 200-E, at the ROM's 1200 8N2;
  without the POKE nothing reaches the serial port.
- random bytes echoed by machine code, no errors and at the real line rate:
  polled at 110, 300, 1200, 4800, 9600, 19200; by interrupt at 1200, 9600,
  19200; through the ROM's own routines ($802A, $802D) at 300, 1200, 9600.
- 7E1, 8O1, 7M2, 7S1, 8N1, 8N2, 5N2 asked of the host port as set.
- CTS off: printing waits; off again mid-listing: stops, resumes without loss.
- port that appears later: connects.
- all CoCo tests as before.

QEMU (emulated FTDI adapter): menu to direct serial and LLIST; BASIC echo at
9600; 64K mode (EXEC 48000) printing; None: LLIST waits; Dragon 32 and MC-10
(Becker port), CoCo printing and DriveWire as before.

Checked against MAME, Oricutron and VICE, and the Rockwell R65C51 datasheet
(later the same day). Changed to match the datasheet: not "ready to send"
while CTS is off; RTS on in echo mode; the transmit interrupt repeats every
character time while idle; DSR/DCD changes interrupt by themselves; parity and
framing error flags. Kept: an overrun loses the new character (datasheet; MAME
and VICE lose the old one), and sending works with DTR off (the datasheet,
MAME and VICE disagree, Oricutron agrees: the Dragon's ROM prints with DTR off).
All host tests above repeated, plus one for each change except DSR/DCD.

## DriveWire on the Dragon, and the guided serial test (2026-12-28)

HDB-DOS hdbdw3dgnsy6551.rom (19200 baud). QEMU: SAVE and COPY on the Dragon 64
and Tano, 29 sectors each, no checksum errors. The Dragon 200-E stalls after
the first sector (0 of 6 on the host), so its menu does not offer DriveWire;
cause not investigated. Real hardware: see the end of this section.

Guided test (Serial > Test the serial port), final programs:
- host (pty, terminal simulated, answers built into the program): all 5 tests
  complete and both 240-character paste-backs without error on cocous, coco,
  coco2bus, coco2b, coco3, coco3h, dragon64, tano, dragon200e. The answers
  about the cable are scripted there: they do not prove that printing waits
  (checked separately with CTS off, see above).
- QEMU, from the menu to the report: CoCo 2B, CoCo 3, Dragon 64. One character
  changed on purpose was reported (WRONG 1, at 34). Stopped after test 1:
  result kept, DriveWire setting unchanged. Stopped before any: says so.

XRoar's -type makes BASIC 1.x print garbage to the serial port for as long as
typed keys are still queued: it skips the ROM's 1 ms delay, which also times
the bits. Stock behaviour; -run alone is not affected. Do not use -type to
answer questions in a test that prints.

Real hardware (T430, Prolific PL2303 adapter 067b:2303, null-modem, terminal
on another computer), guided test on the Dragon 64 and CoCo 3: tests 1 to 4
pass on both (Dragon 1200 8N2, 2400 7E1, 9600 and 19200; CoCo 600, 2400, 1200
and 9600; all 240 pasted characters correct). Test 5: printing did not wait
with the cable unplugged and the line was lost, on both: CTS read as on.
The cable was unplugged at the adapter, so the adapter is suspected; not
confirmed with another one. DriveWire on the Dragon 64
and Tano Dragon: works.

## Cassette as an XRoar patch (2027-01-01, QEMU)

Patch 0003 replaces libgreenbox-tape (LD_PRELOAD). CoCo 2B, image built with it:
- Main card (HDA): CSAVE and CSAVEM; QEMU's recorded audio output and
  tapes/csave-001.wav both decode, 6 of 6 blocks, all checksums OK.
- Chosen card (snd-aloop as the cassette card): CSAVE recorded from the card's
  other end, 3 of 3 blocks OK. After restarting XRoar, CLOAD of that WAV
  played into it: "F TEST", OK, LIST shows the program; no new save file.
- Disk BASIC stays with the cassette on, without naming the cartridge.

Found on the way: the asound.conf that greenbox-sound-out writes (since
2026-12-28) makes ALSA's "default" playback-only and without a card argument.
"default" could not record and "default:CARD=x" did not open at all, so CLOAD,
and CSAVE to a chosen card, could not work. greenbox-session now uses
"sysdefault:CARD=x". Not tested in QEMU: CLOADM; CLOAD from the main
card (QEMU was given no input signal; the device opens).

Real hardware (T430, user, 2027-01-01): CLOAD and CLOADM work with patch 0003.
CSAVE on the T430 (USB audio adapter): only crackles. Cause not confirmed
there yet, but reproduced in QEMU by limiting writes to the stick (15 and 4
per second): the WAV copy was written by the emulator's own thread, which held
up the sound (2 and 1 of 3 blocks decoded from the audio output; the WAV was
fine). Now a separate thread writes the copy: 3 of 3 at both limits, and the
file is complete when XRoar is stopped right after CSAVE.
Later the same day the WAV copy was switched off at the user's request
(commented out in greenbox-session; the patch's -tape-out-save remains).

Retest (T430, user, 2027-01-01), WAV copy off: CSAVE to a cassette on a Radio
Shack CTR-80A, and CLOAD back from it, both work. CSAVEM to a recorder untested.
The libgreenbox-tape package was then removed.

## Settings lost in the menu (2027-01-01)

Reported on the T430: settings back to default after Ctrl+Alt+O. Found and
reproduced in QEMU: changes were written only on Start, Restart or Switch
off; the menu saved an old copy over a volume changed with the keys meanwhile;
on a read-only medium a second change to the same setting had no effect. Now
every change is written at once, into a fresh copy of the file. New item
"Reset all settings to defaults" (asks first, default No). QEMU: power cut
with the menu open, volume keys inside and just before the menu, reset No and
Yes, CD boot: all as expected. Writing a new image to the stick still replaces
greenbox.env.

T430 with this image (user, 2027-01-01): CSAVEM of screen memory to a cassette on
the CTR-80A, and CLOADM back: the saved screen text reappeared.

## One sound device, and volume keys on USB adapters (2027-01-01)

T430, C-Media USB adapter: the volume keys had no effect. Such adapters get a
software volume (softvol "Master"); from the second emulator start on,
greenbox-sound-out took its own control for a hardware one and left it out of
asound.conf. It now looks for the hardware controls' full names. Mute works on
the software volume too. The cassette has no card setting any more: it uses
the sound device (GREENBOX_SOUND) for input and output, at its volume;
GREENBOX_TAPE_CARD in an old greenbox.env is ignored. QEMU, USB and HDA card,
second start: volume keys, mute and unmute change the level; CSAVEM 4 of 4
blocks at 49%. Retest on the T430 pending.

## Cassette always connected (2027-01-01, QEMU)

No cassette setting any more (GREENBOX_TAPE is ignored): the port is always
on the sound device. Default greenbox.env: CSAVE on the main card 3 of 3
blocks; on one loopback device, CSAVE, NEW, CLOAD and LIST in the same session
work on the CoCo 2B and on the MC-10 (no motor control: its live tape is never
paused, and a second of silence ends a recording). -load-tape and -tape-write
files are used instead of the sound device when given, so the serial test
keeps its result file (the test itself not rerun). The input is heard 0.6 s
late, so XRoar never has to wait for it. CoCo BASIC switches the motor on
briefly at power-up, so the input opens then.

Then -tape-out-save (WAV copies of CSAVE) was removed from patch 0003 altogether,
at the user's request; the save and load tests above repeated, same results.

T430 with this image (user, 2027-01-01): CSAVEM to the cassette and CLOADM back
work, with the cassette always connected and no cassette setting.

T430 (user, 2027-01-01): volume keys work on the USB adapter, settings stay
after the menu, and the guided serial test worked. It didn't say what to set
flow control to; the test, menu and guides now say "none" (GreenBox watches CTS
itself and never uses XON/XOFF).

## Volume box keys (2027-01-01, QEMU)

The menu's volume box said left/right, but these only moved between its
buttons, and up made it quieter (dialog's defaults). Now right/up is louder and
left/down quieter (usr/lib/greenbox/dialogrc, used for this box only). Checked:
each arrow key, Enter saves, Tab to Cancel doesn't. The Graphics box is wider,
so its first choice is no longer cut off. Version 1.1 still has both mistakes.
