# GreenBox

**Turn an old PC into a dedicated Tandy Color Computer or Dragon.**

[![A ThinkPad T430 laptop running GreenBox as a CoCo 2, showing the green Extended Color BASIC screen, with a cassette recorder, tapes and a USB serial adapter connected](docs/images/greenbox_booted_coco.jpg)](https://youtu.be/hj5xFFtlT28)

*A ThinkPad T430 running as a CoCo 2, with a real cassette recorder and a USB
serial adapter.*

**Videos**

* [▶ Loading a BASIC program from a real cassette with CLOAD](https://youtu.be/hj5xFFtlT28)
* [▶ Loading "The King" from its original cassette with CLOADM](https://youtu.be/mXLiYlES-o4)
* [▶ A tour of the settings menu](https://youtu.be/fzHinaB8qns) (2 minutes, no sound)

### [⬇ Download the latest release for testing](https://github.com/qbancoffee/greenbox/releases)

You may want to start with `greenbox-usb.img`, for a USB stick. You also need to
[add your own ROM files](#files-you-need-to-add).

GreenBox is a bootable USB stick image (and ISO) for x86 PCs. Write it to
a stick, copy your ROMs onto it, and boot: the green CoCo/Dragon screen
appears, with no desktop, no login and no Linux boot messages. Install it onto
the PC's own disk and the old PC becomes a CoCo/Dragon for good.

The name comes from the green screen of the Motorola MC6847 video chip
shared by the CoCo, Dragon, MC-10 and Alice. Most of these computers were
built around a Motorola reference design and are related cousins.

## Contents

- [Quick start](#quick-start)
- [Files you need to add](#files-you-need-to-add)
- [Overview](#overview)
- [Why this exists](#why-this-exists)
- [Status](#status)
- [Features](#features)
- [Tested hardware](#tested-hardware)
- [Building](#building)
- [Running in QEMU](#running-in-qemu)
- [The GBOXDATA stick](#the-gboxdata-stick)
- [Maintenance](#maintenance)
- [Making the HDB-DOS files](#making-the-hdb-dos-files)
- [What the build downloads ready-made](#what-the-build-downloads-ready-made)
- [Credits](#credits)
- [Licensing](#licensing)
- [Source tree](#source-tree)

## Quick start

1. **Get the image.** Download `greenbox-usb.img` from the
   [Releases page](https://github.com/qbancoffee/greenbox/releases), or
   [build it yourself](#building).
2. **Write it to a USB stick**, 1 GB or larger. This erases the stick. On
   Windows or Mac, use balenaEtcher (or Rufus on Windows, in "DD Image mode").
   On Linux, find the stick with `lsblk`, unmount it, then, with its name in
   place of `sdX`:

   ```sh
   sudo dd if=greenbox-usb.img of=/dev/sdX bs=4M conv=fsync
   ```

3. **Copy your ROMs.** Once the image is written, remove the stick and plug it
   back in, so that the PC sees its new contents. It shows up as a drive called
   `GBOXDATA`. Copy [your ROM files](#files-you-need-to-add) into its `roms`
   folder, then eject it properly.
4. **Boot the PC from the stick.** Turn Secure Boot off in the BIOS/UEFI
   settings, then pick the stick in the PC's boot menu (usually F12, F11, F8,
   Esc or F9).
5. **Choose the computer.** It starts as a CoCo 2. For another one, press
   Ctrl+Alt+O to open the settings menu.

Leave the stick plugged in while it runs. To turn the PC off, just switch it
off (wait a second after a SAVE).

| Key | What it does |
|---|---|
| Ctrl+Alt+O | settings menu (stops the emulated computer) |
| Ctrl+R / Ctrl+Shift+R | reset / power-cycle the emulated computer |
| Ctrl+Z | keys by position (games) or as printed on your keyboard (typing) |
| Volume keys, or Ctrl+Alt+Up/Down | volume |

To run without the stick, choose "Install onto this PC's disk" in the settings
menu. **This erases the whole disk.**

The [user manual](MANUAL.txt) covers each step in detail, and also disks,
profiles, cassettes, serial and DriveWire, gamepads, NitrOS-9 and
troubleshooting.

## Files you need to add

GreenBox comes **without the computers' ROMs**: they are copyrighted. Nothing
starts until you copy your own into the `roms` folder of the stick (the
`GBOXDATA` drive). Without them the screen shows only a checkerboard of
characters. The file names must be exactly these, in lower case.

**ROMs**

| Computer | To run it | For floppy disk images (`.dsk`), add |
|---|---|---|
| CoCo 1 | `bas13.rom`, `extbas11.rom` | `disk11.rom` |
| CoCo 2 | `bas13.rom`, `extbas11.rom` | `disk11.rom` |
| CoCo 3 (NTSC), also with the 6309 | `coco3.rom` | `disk11.rom` |
| CoCo 3 (PAL), also with the 6309 | `coco3p.rom` | `disk11.rom` |
| Dragon 64, Tano Dragon | `d64rom1.rom`, `d64rom2.rom` | `ddos12a.rom` |
| Dragon 32 | `d32.rom` | `ddos12a.rom` |
| Dragon 200-E | `d200e_1.rom`, `d200e_2.rom`, `d200e_26.rom` | `ddos12a.rom` |
| Dragon Professional | `alpha-boot-v1.0.rom`, `alpha-basic.rom` | not tested |
| Deluxe CoCo | `deluxe.rom` | not tested |
| Tandy MC-10 | `mc10.rom` | not available |
| Matra Alice | `alice.rom` | not available |

You only need the files for the computers you want to use. Older versions also
work: `bas12.rom` or `bas11.rom`, `extbas10.rom`, `disk10.rom`, and
`sdose6.rom` (SuperDOS) for the Dragons.

**HDB-DOS files, for DriveWire**

To use DriveWire, also copy the HDB-DOS file for your computer into the same
`roms` folder:

| Computer | HDB-DOS file | DriveWire server speed |
|---|---|---|
| CoCo 1 | `hdbdw3cc1.rom` | 38400 |
| CoCo 2 | `hdbdw3cc2.rom` | 57600 |
| CoCo 3 | `hdbdw3cc3.rom` | 115200 |
| Dragon 64 | `hdbdw3dgnsy6551.rom` | 19200 |
| Tano Dragon | `hdbdw3dgnsy6551.rom` | 19200 |
| Dragon 32 | untested | |
| Dragon 200-E | stalls | |

The images on the Releases page do not include these files: see
[Making the HDB-DOS files](#making-the-hdb-dos-files). If you build GreenBox
yourself with `make`, they are built in. DriveWire also needs a serial port or
USB serial adapter, a null-modem cable, and a DriveWire server on another
computer: see [MANUAL.txt](MANUAL.txt).

## Overview

* Base: **Buildroot 2026.02 LTS**, Linux 6.18 LTS, BusyBox, eudev
* Emulator: **XRoar 1.13.1**, plus two patches for the built-in serial ports, on SDL2 with KMS/DRM (no X11).
  CoCo 1/2/3 (6809 and 6309), Deluxe CoCo, Dragon 32/64/200-E/Professional,
  Tano Dragon, Tandy MC-10, Matra Alice
* Boots on **BIOS and UEFI**, from one USB stick that also holds your ROMs,
  disks and settings, or from an internal disk after installation
* Reaches the emulator about 2 s after the kernel starts in QEMU, and 3.7 s
  on a ThinkPad T430

How it's built, from the emulated computer down to the real devices:

[![Diagram: the PC boots Linux and starts XRoar, whose screen, keys, sound, cassette port, serial port and disks each connect through software and Linux drivers to the PC's hardware](docs/images/architecture.svg)](docs/images/architecture.svg)

New here? Start with the [Quick start](#quick-start); the details are in the
[user manual](MANUAL.txt). The full write-up of the
project (what was built, problems solved, decisions, test results) is in
[docs/project-report.md](docs/project-report.md).

> **This whole project was vibe coded**: it was built by describing what I
> wanted to an AI assistant (Claude Code) and testing the results in QEMU
> and on real PCs.

## Why this exists

I had an older laptop and desktop that I was going to e-recycle, because
they were borderline usable even with Linux installed. Then it occurred to
me that I could make them dedicated CoCo machines.

I thought about how much of a chore it would be to install Linux on each
one and then configure an emulator on each. I wondered if something could
be created that would let you just boot off a USB stick and start using a
CoCo emulator.

I also wanted it to be usable almost like a real CoCo, meaning that you
could interact with peripherals. Today that works with cassette tape
recorders, through the sound card, and with serial ports, for DriveWire.
Maybe hardware will be developed in the future to allow the use of a
cartridge port.

## Status

Phases 1-3 of the brief are done: proof of concept, real hardware, and the
appliance features (installer, menu, profiles, updates). Phase 4, a link
to real CoCo hardware, is on hold until the adapter hardware is built.

## Features

**Using it**

* **Settings menu**: press Ctrl+Alt+O while the emulator runs, or hold
  Space at power-on. It sets the computer, the disk in drive 0, serial,
  keyboard, volume and graphics, and offers profiles, import,
  install, a diagnostic log, a maintenance shell, restart and power-off.
  It edits `GBOXDATA/greenbox.env` in place (comments and line endings kept).
* **Profiles**: named sets of per-game settings (computer, disk,
  DriveWire or serial port, extra XRoar options) in `GBOXDATA/profiles/NAME.env`.
* **ROMs** under XRoar's own file names only (`roms/README.TXT`). The menu
  lists all 16 XRoar machines and marks those whose ROM is missing.
* **Import** ROMs, disk and tape images from a second USB stick
  (FAT/exFAT/NTFS/CD, read-only), with a checklist.
* **Installer**: installs onto an internal SATA, NVMe, eMMC or USB disk
  (BIOS and UEFI), keeping ROMs, disks, profiles and settings. "Update"
  replaces only the system and can copy new ROMs from the stick.
* **Volume**: laptop media keys or Ctrl+Alt+Up/Down while running.
* **Sound device**, one for everything: automatic (the speaker/headphone jack, else the
  monitor's HDMI/DisplayPort sound), or chosen in the menu; volume control
  works on HDMI too (software volume).
* **Keyboard**: language (20 layouts), physical layout, and positional or
  translated key mapping.
* **USB gamepads** act as the CoCo joysticks (first pad right, second left).
* **DriveWire** over a USB serial adapter to a DriveWire server on another
  computer through the emulated CoCo's own serial port, like a real CoCo
  (38400, 57600 or 115200 baud for the CoCo 1, 2 and 3), or the Dragon 64's
  and Tano Dragon's (19200). Needs HDB-DOS, see
  [Files you need to add](#files-you-need-to-add).
* **The CoCo's or Dragon 64's own serial port**: terminal programs, modems,
  `DLOAD` and printers, through a USB serial adapter or a serial
  port built into the PC. For the other computers, a simpler substitute
  offers BASIC printing and a two-way channel for your own programs. The
  RS-232 Pak is not emulated. Serial communication works on real hardware,
  but [no real printer has been tried yet](#help-wanted-a-serial-printer).
* **Guided serial port test** in the menu: a BASIC program on the emulated
  computer explains each step, checks the data, and leaves a report in
  `GBOXDATA/serial-test.txt`.
* **Cassette through the sound card**, always connected: CLOAD/CLOADM from a real cassette
  player or a WAV played on another computer; CSAVE to a recorder.
  Videos: [CLOAD](https://youtu.be/hj5xFFtlT28), [CLOADM](https://youtu.be/mXLiYlES-o4).
* **Free software on the stick**: NitrOS-9 3.3.0 boot disks for every
  machine (`disks/`), their DriveWire versions (`disks/drivewire/`), and
  the source code of the free software included (`sources/`).
* **Crash handling**: if XRoar stops with an error, the menu opens with
  the reason instead of restarting it.

**Under the hood**

* Read-only zstd SquashFS system (`boot/rootfs.sqfs`) read from the medium
  on demand under a tmpfs overlay: power loss cannot corrupt it, and RAM
  in use with the emulator running is about 60-70 MB.
* **Every GPU**: all display drivers are modules loaded by udev for the
  GPU present, with all firmware: Intel i915/xe, AMD radeon/amdgpu, NVIDIA
  nouveau (with GSP), GMA 500, VirtualBox, Hyper-V, VMware, QEMU,
  DisplayLink USB 2.0. Mesa draws on the GPU with i915 (Intel gen2-3),
  crocus (gen4-7), iris (gen8+), r300/r600/radeonsi and nouveau; anything
  else uses the firmware framebuffer and llvmpipe (CPU drawing).
* XRoar is the stock release plus three patches: the CoCo's and the Dragon 64's serial ports, and the cassette port through the sound card
  (`external/package/xroar/`). Everything else the appliance adds lives around it:
  `greenbox-keys` reads hot keys straight from evdev, `libgreenbox-print.so`
  (LD_PRELOAD) makes BASIC printing on the Dragon 32 and MC-10 immediate, where socat bridges
  the serial port. SDL2 carries three small KMS/DRM patches found on real
  hardware (`external/patches/sdl2/`).
* `GBOXDATA/greenbox-log.txt` is written 15 s after every boot (hardware, GPU,
  sound, storage, XRoar log, kernel log), so a machine with a blank screen
  can be diagnosed from another PC. The settings menu can also save it to
  any FAT32/exFAT USB drive, for example when running from a CD.

## Tested hardware

| Machine | CPU | RAM | Graphics | Boot | Notes |
|---|---|---|---|---|---|
| Lenovo ThinkPad T430 | Intel Core i5-3320M, 2.6 GHz (Ivy Bridge) | 8 GB | Intel HD 4000 (i915) | Legacy BIOS (CSM), USB 2.0 stick | Main test machine. Boots to XRoar in 3.7 s. CoCo 2 and CoCo 3 games run at full speed (after the CPU governor fix). Volume buttons, settings menu, installer and "Update the system only" confirmed. |
| ECS LIVA (BAT-MINI) | Intel Celeron N2807, 1.58 GHz (Bay Trail) | 2 GB | Intel Bay Trail gen7 (i915, crocus) | UEFI | Was very sluggish with CPU drawing at 1600x1200; runs well with the crocus GPU driver. Installs to and runs from its internal eMMC (needed Bay Trail LPSS/GPIO kernel support). |
| HP ENVY m7 Notebook (80E6) | Intel Core i7-6500U, 2.5 GHz (Skylake) | 16 GB | Intel HD 520 (i915, iris) + NVIDIA GeForce 940M (GM108, nouveau; Optimus, no outputs) | UEFI | Works. First real machine on iris. Emulator at 4.2 s; Intel display firmware and HD-audio link to i915 fine with i915 as a module; nouveau loads for the unused 940M. |
| Gigabyte B550M DS3H AC R2 (desktop) | AMD Ryzen 5 5500F, 6 cores | 16 GB | AMD Radeon RX 7600 (Navi 33, amdgpu), HDMI at 2560x1080 | Legacy BIOS (CSM) | First AMD GPU: picture works. No sound at first: card 0 was the Radeon's HDMI audio, which has no device 0, so ALSA's default output failed. Fixed by choosing the output automatically: GreenBox now picks the motherboard Realtek ALC1220 jack, and sound works through headphones. |
| Dell Inspiron 660 (desktop) | Intel Core i5-3330, 3.0 GHz (Ivy Bridge) | 8 GB | Intel HD 2500 (i915, crocus), HDMI at 1920x1200 | UEFI | Works. Emulator started 5 s late because DriveWire was "auto" with no adapter plugged in at power-on (the wait now happens once per boot only). |
| Dell Latitude 7290 | Intel Core i7 (Kaby Lake R) | — | Intel (i915) | — | Boots and runs. Ctrl+Alt+O opens the menu. |

Also confirmed on real hardware: DriveWire 4 over a USB serial adapter
(CoCo 2), a PDP Xbox One controller, CLOAD and CLOADM from a cassette
player and from WAV files, CSAVE and CSAVEM to a cassette recorder, profiles, the update copying new ROMs, the
MC-10 and Alice, and the menu volume fix. Not yet tried on real hardware:
NVIDIA as the display GPU, import, a real printer. QEMU (BIOS and
UEFI, ISO and USB) is tested for every change. UEFI Secure Boot must be
disabled.

### Help wanted: a serial printer

Serial communication works on real hardware: DriveWire, and `LLIST` to a
terminal program on another computer. Printing to a real printer has not been
tested, because we don't have one. If you have a serial printer and try it,
please [open an issue](https://github.com/qbancoffee/greenbox/issues) with the
printer, the serial adapter and the computer you chose in GreenBox, and whether
it worked, so we can list it as tested. `MANUAL.txt` explains the setup
under "SERIAL: PRINTERS, MODEMS, DRIVEWIRE".

## Building

Tested with Ubuntu 24.04. Other versions of Linux may work too, but the package
names can differ:

```sh
sudo apt install build-essential git wget cpio unzip rsync bc file \
                 libncurses-dev qemu-system-x86 qemu-system-gui ovmf
make            # first build: about 2-3 hours on a fast PC (it also builds
                # LLVM/clang for the build machine); downloads about 1.2 GB
```

Compiled objects are cached in `build/ccache` (ccache), so a rebuild after
`make clean` is much faster than the first build. `make clean` keeps the
downloads and the cache; `make distclean` removes everything under `build/`.

Images in `build/output/images/`:

| Image | Use |
|---|---|
| `greenbox-usb.img` (512 MB) | **Single USB stick** (1 GB or larger). One FAT32 partition labelled `GBOXDATA` holds the boot files (hidden) and the user's files, all editable from any PC. GRUB in the MBR for BIOS, `\EFI\BOOT\BOOTX64.EFI` for UEFI. |
| `greenbox.iso` (227 MB) | CD, or a read-only stick. User data then goes on a second `GBOXDATA` stick. |

The partition size can be changed with `GREENBOX_USB_IMAGE_MB=1024 make`.
To write the stick (this erases it):

```sh
sudo dd if=build/output/images/greenbox-usb.img of=/dev/sdX bs=4M conv=fsync
```

## Running in QEMU

```sh
make qemu-stick                  # single-stick image as a USB stick (UEFI)
scripts/run-qemu.sh stick-bios   # same, legacy BIOS
make qemu / make qemu-efi        # ISO as a CD (BIOS / UEFI)
```

`make qemu-stick` runs a writable copy, `build/qemu-stick.img`. To add
ROMs to it: `mcopy -i build/qemu-stick.img@@1M my-roms/*.rom ::/roms/`.
See [TESTING-QEMU.txt](TESTING-QEMU.txt).

## The GBOXDATA stick

```
GBOXDATA/
  greenbox.env          all settings (the menu edits it; any text editor works)
  roms/             your ROMs, XRoar names: bas13.rom extbas11.rom disk11.rom coco3.rom ...
  disks/            .dsk/.vdk/.jvc/.dmk images, incl. the NitrOS-9 boot disks
  disks/drivewire/  NitrOS-9 for booting from a DriveWire server
  profiles/         saved profiles (NAME.env)
  sources/          source code of the free software included
  greenbox-log.txt      diagnostic report from the last boot
  xroar.conf        optional: your own XRoar configuration
```

Sticks and installed disks made before the project was renamed GreenBox
(label `COCODATA`, settings in `coco.env` with `COCO_*` names) still
work: at the first boot their settings and profiles are converted to
`greenbox.env` and `GREENBOX_*`, and the old file is kept as
`coco.env.old`.

ROMs are not included: the Tandy and Dragon ROMs are copyrighted, and no
free replacement exists. For personal builds only, ROMs placed in the
project's `roms/` folder are baked into the image (never distribute such
an image).

## Maintenance

* Hold **Shift** at power-on for the boot menu: verbose boot, maintenance
  shell, safe graphics (`nomodeset`).
* `GREENBOX_GPU=software` in `greenbox.env` forces CPU drawing if a GPU driver
  misbehaves.
* In QEMU, a root login (no password, development only) is on the serial
  console.

## Making the HDB-DOS files

Only for the images from the Releases page, and only for DriveWire. On Linux,
install `git`, `make` and [lwtools](http://www.lwtools.ca/), then:

```sh
git clone -b v2.7.0 https://github.com/nitros9project/toolshed
cd toolshed/cocoroms
lwasm --symbol-dump --no-output equates.asm bas.asm extbas.asm > ecb_equates.asm
cd ../hdbdos
make AS="lwasm -r --pragma=condundefzero,nodollarlocal,noindex0tonone" \
     hdbdw3cc1.rom hdbdw3cc2.rom hdbdw3cc3.rom hdbdw3dgnsy6551.rom
```

Copy the four `.rom` files from `toolshed/hdbdos` into the `roms` folder of
the stick.

## What the build downloads ready-made

`make` downloads everything it needs by itself, except the ROMs, and checks it
against known checksums. Almost all of it is source code that is compiled on
your PC. These parts come ready-made:

| What | Where from |
|---|---|
| Hardware firmware, for graphics (Intel, AMD, NVIDIA). The makers publish no source | [linux-firmware 20251011](https://cdn.kernel.org/pub/linux/kernel/firmware/) from kernel.org |
| Compiler and C/C++ system libraries | [Bootlin toolchain](https://toolchains.bootlin.com/downloads/releases/toolchains/x86-64/tarballs/) x86-64 glibc stable 2025.08-1 ([source](https://toolchains.bootlin.com/downloads/releases/sources/)) |
| NitrOS-9 disk images | [NitrOS-9 3.3.0](https://sourceforge.net/projects/nitros9/files/releases/v3.3.0/) (source included) |
| **The computers' ROMs** | **not downloaded**: copy your own, see [Files you need to add](#files-you-need-to-add) |

If you publish images, run `make share` and then `make sources`, and put the
`greenbox-sources-VERSION.tar` from `build/share/` next to them. It holds the
source code and licence texts that must go with the images, about 0.5 GB.

## Credits

**[XRoar](https://www.6809.org.uk/xroar/) is the work of Ciaran Anscomb.** It
is the emulator at the heart of GreenBox: every CoCo, Dragon, MC-10 and Alice
you see on the screen is XRoar. GreenBox only wraps it in a system that boots
straight into it. Thank you, Ciaran.

GreenBox also builds on:

* [Buildroot](https://buildroot.org/), which builds the whole system, and
  [Linux](https://www.kernel.org/), [BusyBox](https://busybox.net/) and
  [GRUB](https://www.gnu.org/software/grub/)
* [SDL](https://www.libsdl.org/), [Mesa](https://www.mesa3d.org/) and
  [ALSA](https://www.alsa-project.org/), for the picture, keyboard and sound
* The [ToolShed](https://github.com/nitros9project/toolshed) project, for
  HDB-DOS, which makes DriveWire work
* [lwtools](http://www.lwtools.ca/) by William Astle, the assembler that builds
  HDB-DOS

These projects are not affiliated with GreenBox. Please report GreenBox
problems here, not to them.

## Licensing

* GreenBox itself (the build configuration, scripts, tools and docs in
  this repository) is free software under the GNU General Public License,
  version 3 or (at your option) any later version: see [LICENSE](LICENSE).
* XRoar (GPL-3.0+), Linux, Buildroot, Mesa and the other packages keep
  their own licences; firmware is redistributed under the linux-firmware
  licences.
* NitrOS-9 3.3.0 is GPLv2 per its project page; its source ships in
  `sources/`.
* HDB-DOS comes from the ToolShed project, which does not state a licence for
  it. It is built from source for your own image, but left out by
  `make share`.
  ToolShed's Tandy ROM disassembly is used only at build time to generate
  the BASIC entry-point addresses, and is never shipped.
* No Tandy or Dragon ROMs and no commercial software are in this repository.
* `make share` builds images to give to others, in `build/share/`: without the
  ROMs in `roms/` and without HDB-DOS. DriveWire then needs `hdbdw3*.rom` in
  the stick's `roms` folder.

## Source tree

```
Makefile                               top-level wrapper (pins the Buildroot version)
external/                              BR2_EXTERNAL tree: everything project-specific
  configs/greenbox_x86_64_defconfig    the whole system configuration
  package/xroar/                       XRoar 1.13.1 (SDL2 + ALSA) + serial port and cassette patches
  package/greenbox-keys/               evdev hot keys (menu, volume, Space at power-on)
  package/greenbox-serial/             libgreenbox-print.so: immediate printing to the serial port; serial test programs (test/)
  package/greenbox-hdbdos/             HDB-DOS ROMs built from ToolShed source
  package/lwtools/                     6809 assembler for the build machine
  package/greenbox-free-disks/         NitrOS-9 disks and source for the stick
  package/mesa3d-intel/                crocus + iris without OpenCL on the target
  package/linux-firmware-nvidia/       NVIDIA firmware (Buildroot has no option)
  patches/sdl2/                        KMS/DRM fixes found on real hardware
  board/greenbox/
    linux.fragment                     kernel options added to x86_64_defconfig
    busybox.fragment
    grub-early.cfg, grub.cfg           boot medium search, hidden menu, command line
    post-build.sh, post-image.sh       rootfs trimming; ISO and USB image
    genimage-usb.cfg                   USB image layout (MBR + GRUB + FAT32 GBOXDATA)
    gboxdata/                          files placed on the stick (greenbox.env, READMEs)
    initrd/init                        finds the medium, mounts rootfs.sqfs + overlay
    rootfs-overlay/usr/sbin/           greenbox-session, greenbox-menu, greenbox-install,
                                       greenbox-import, greenbox-audio, greenbox-diag, ...
scripts/run-qemu.sh
docs/                                  project report, architecture, measurements
roms/                                  your ROMs, git-ignored (never distributed)
```

After editing overlay files, run `make` again. Buildroot never deletes
files removed from the overlay: delete them from `build/output/target`
too. A changed configure option of a package needs `make <pkg>-dirclean`
(Buildroot builds without dependency tracking).
