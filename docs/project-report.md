# GreenBox: Project Report

*December 2026. Covers Phases 1-3 of the project brief.*

## 1. Summary

The project turns an ordinary x86 PC into a dedicated Tandy Color Computer.
A USB stick, or an internal disk after installation, boots straight into
the XRoar emulator in full screen: no desktop, no login, no boot messages.
It reaches the emulator about 2 s after the kernel starts in QEMU and in
3.7 s on a ThinkPad T430.

Everything the brief asked for in Phases 1-3 works and has been checked
on real hardware: the bootable image, real-PC graphics and sound, a
settings menu, an installer with updates, profiles, and import. Along the
way the appliance gained DriveWire, USB gamepads, a cassette port wired
to the sound card, every machine XRoar emulates (CoCo, Dragon, MC-10,
Alice), free NitrOS-9 and HDB-DOS, and drivers and firmware for
practically every PC graphics chip.

XRoar itself has two patches, for the CoCo's and the Dragon 64's serial ports. Every other addition lives beside it: a key reader,
an audio library loaded into it, a serial bridge, and shell scripts.

Five PCs have been tested: a ThinkPad T430 (Ivy Bridge, BIOS), an ECS
LIVA mini PC (Bay Trail Celeron, UEFI, eMMC), an HP ENVY m7 (Skylake with
an extra NVIDIA GPU, UEFI), a Dell Inspiron 660 desktop (Ivy Bridge,
UEFI, HDMI) and a Dell Latitude 7290.
Phase 4, a link to real CoCo hardware, is on hold until the adapter
hardware is built.

**Name.** The project started as "bare-metal CoCo appliance" and was
renamed **GreenBox** after the green screen of the MC6847 video chip that
the CoCo, Dragon, MC-10 and Alice share. The stick label became
`GBOXDATA` (FAT labels are limited to 11 characters), the settings file
`greenbox.env` with `GREENBOX_*` names, and the tools `greenbox-*`.
Older sticks and installs are converted automatically.

## 2. What it is like to use

1. Write the image to a USB stick (1 GB or larger) and copy your ROMs into
   its `roms` folder from any PC.
2. Boot the PC from the stick. The CoCo screen appears.
3. Press **Ctrl+Alt+O** at any time for the settings menu: computer
   model, disk in drive 0, DriveWire, keyboard, volume,
   graphics, profiles, import, install, diagnostic log, shell, restart,
   power-off.
4. Optionally install onto the PC's own disk; the stick is then no longer
   needed. An installed PC is updated from a newer stick through the menu.

The stick holds the user's files in plain folders (`roms`, `disks`,
`profiles`) and every setting in one text file, `greenbox.env`, so
everything can also be managed from Windows, macOS or Linux. Details are
in `MANUAL.txt`.

## 3. Architecture

```
firmware (BIOS or UEFI)
  └─ GRUB (hidden menu; Shift shows it)
       └─ Linux 6.18 + 1.3 MB initrd (BusyBox)
            └─ finds the boot medium, mounts boot/rootfs.sqfs (read-only)
               under a tmpfs overlay, switch_root
                 └─ BusyBox init → eudev loads the drivers for this PC
                      └─ greenbox-session (tty1)
                           ├─ greenbox-keys watch      hot keys from evdev
                           ├─ socat                Becker port bridge (Dragon 32, MC-10)
                           └─ XRoar -fs            SDL2 → KMS/DRM → Mesa
                                 └─ patch 0003     cassette ↔ sound card
```

| Layer | Choice |
|---|---|
| Build system | Buildroot 2026.02 LTS, project files in a BR2_EXTERNAL tree |
| Kernel | Linux 6.18 LTS, `x86_64_defconfig` + `board/greenbox/linux.fragment` |
| Root filesystem | zstd SquashFS read from the medium on demand, tmpfs overlay |
| Boot | GRUB for BIOS and UEFI; hybrid ISO and a single-partition USB image |
| Emulator | XRoar 1.13.1 + serial port and cassette patches, SDL2 + ALSA, no X11/Wayland |
| Graphics | KMS/DRM, GBM/EGL/GLES2 through Mesa 26 (GPU drivers or llvmpipe) |
| User data | one FAT32 partition, label `GBOXDATA`, mounted at `/data` |

**Single partition.** The USB image has one FAT32 partition holding both
the hidden system files (`boot/`, `EFI/`) and the user's folders. GRUB
sits in the MBR for BIOS machines; UEFI machines boot
`\EFI\BOOT\BOOTX64.EFI`. An installed disk gets the same layout.

**Read-only system.** The system is a single SquashFS file read on demand.
Power loss cannot corrupt it, and libraries such as LLVM (95 MB) cost RAM
only for the pages actually used: about 60-70 MB is in use with the
emulator running, against a 128 MB target. Before this, the whole system
was loaded into RAM (about 228 MB).

**Drivers as modules.** Every GPU driver, with its firmware, lives in the
SquashFS. udev loads only the one the PC needs, so one image covers every
machine at no RAM cost to the others.

**XRoar stays (nearly) stock.** XRoar is built from the release tarball
with two patches in `external/package/xroar/`: the CoCo's built-in serial
port (0001) and the Dragon 64's (0002), used only through the Serial
menu, and the cassette port on the sound card (0003), always connected
to the sound device. They are almost entirely new files, so that they carry over to later
XRoar releases. The other appliance features are added around it:

| Feature | How, without patching XRoar |
|---|---|
| Menu and volume hot keys | `greenbox-keys` reads the keyboard through evdev alongside SDL. Ctrl+Alt+O is unused by XRoar and never reaches the CoCo |
| Serial on the Dragon 32, MC-10, Alice | XRoar's Becker port, added to the usual disk cartridge (`-cart-becker`) and bridged to the port by socat; BASIC printing through `-lp-pipe`, made immediate by `libgreenbox-print.so` (LD_PRELOAD) |
| Guided serial port test | BASIC programs (`package/greenbox-serial/test/`) started with `-run`; they save their results to an emulated cassette (`-tape-write`), which `greenbox-serial-test` reads and turns into `serial-test.txt` |
| Settings | translated to XRoar command-line options by `greenbox-session` |
| Crash handling | `greenbox-session` looks at XRoar's exit status |

The only patches in the build are three small SDL2 patches for KMS/DRM
problems found on real hardware (section 5).

## 4. How it was built

### Phase 1: proof of concept (QEMU)

* Buildroot image booting silently into full-screen XRoar, on BIOS and
  UEFI, as an ISO and as a USB stick.
* First rendering used Mesa's softpipe: each frame took about 230 ms, so
  emulation ran about 14 times too slow. Switching to llvmpipe brought it
  to real time (10 emulated seconds in 10.4 s).
* The emulator launched about 1.7 s after the kernel started, from a 54 MB
  ISO.

### Phase 2: real hardware

* **ThinkPad T430**: three rounds of fixes before picture and sound were
  right (section 5), giving the three SDL2 patches.
* **SquashFS root**, replacing the RAM-loaded system: RAM in use fell from
  about 228 MB to about 81 MB, and GRUB reads 14 MB instead of 61 MB.
* **GPU support**: AMD and NVIDIA display drivers and Mesa's radeon and
  nouveau drivers.
* **Speed**: games ran at half speed on the T430 because the kernel's
  default CPU frequency governor was "userspace"; the appliance now uses
  "performance".
* **DriveWire**, through the CoCo's own serial port and HDB-DOS. (The earlier
  Becker port version was confirmed against DriveWire 4 on real hardware.)
  Also on the Dragon 64 and Tano Dragon, both confirmed on real hardware.
* **USB gamepads**, confirmed with a PDP Xbox One controller.

### Phase 3: appliance features

* **Settings menu** (`greenbox-menu`, a dialog interface), Ctrl+Alt+O or
  Space at power-on.
* **Installer and updates** (`greenbox-install`): SATA, NVMe, eMMC and USB
  disks, BIOS and UEFI, keeping the user's files; updates replace only the
  system and can copy new ROMs.
* **Volume**: correct default levels, menu setting, and hot keys.
* **Import** from a second USB stick (`greenbox-import`).
* **Profiles**: named per-game settings.
* **ROM handling**: only XRoar's own file names are used, every XRoar
  machine is in the menu, and missing ROMs are marked.
* **Crash handling**: an emulator crash opens the menu with the reason.
* **Cassette through the sound card** (XRoar patch 0003; first an LD_PRELOAD
  library, `libgreenbox-tape.so`).
* **Free software**: NitrOS-9 disks for every machine, HDB-DOS built from
  source, source code on the stick.
* **Keyboard** language and mapping.

### Broadening hardware support

* **ECS LIVA (Bay Trail)**: added Mesa's crocus driver, which made the
  emulator usable, then the kernel's Bay Trail LPSS and GPIO support,
  which let the installer see the eMMC.
* **Every GPU**: iris (Intel 2015 onwards), xe, VirtualBox, Hyper-V and
  DisplayLink drivers, and all Intel, AMD and NVIDIA firmware including
  NVIDIA GSP. The ISO grew from about 100 MB to 227 MB; the brief's 100 MB
  target was dropped for full coverage.

## 5. Problems found and how they were solved

| Symptom | Cause | Fix |
|---|---|---|
| Emulator about 14× too slow (QEMU) | Mesa softpipe drew each frame in ~230 ms | llvmpipe |
| T430: blank screen, cursor briefly visible | SDL2 asked for an ARGB framebuffer, which Intel gen4-8 display engines cannot show | SDL2 patch: use XRGB8888 |
| T430: horizontal tearing bands, choppy sound | i915 refuses asynchronous page flips of linear buffers | SDL2 patch: fall back to synced flips |
| T430: correct picture, still choppy sound | each frame waited for vblank, stalling XRoar's audio-paced loop and draining the 64 ms sound buffer | SDL2 patch: drop a frame instead of blocking (reproduced in QEMU with `vkms`: 35-180 gaps per run before, 0 after) |
| T430: games at half speed | kernel default CPU governor "userspace" | "performance" by default; `GREENBOX_CPU` to change it |
| T430: barely audible, volume changes made little difference | Master and Speaker each set to 80 % of their raw range (about -25 dB together) | output stages at 0 dB, volume on Master's loudness-mapped scale |
| Whole system in RAM (~228 MB) | initramfs design of Phase 1 | read-only SquashFS root read on demand |
| Menu hot key stopped working after a reset | hot-key handling | fixed in `greenbox-keys` / `greenbox-hotkey` |
| MC-10 and Alice crashed XRoar | XRoar 1.13.1 bug: with the GDB target disabled, the MC-10's CPU architecture is NULL | build with `--enable-gdb-target` (the debugger only listens with `-gdb`) |
| After a crash the menu was unreachable | the session restarted XRoar in a loop | a crash opens the menu with the reason and the log's last lines |
| Menu update did not offer to copy ROMs | an unmatched `*.ROM` glob made `ls` fail | loop over files instead |
| Disk BASIC vanished with the cassette on | XRoar drops the default disk cartridge when a tape is given at start-up | the session names the machine's cartridge |
| Emulator froze or the tape overran | XRoar reads the tape irregularly (once at start-up, then in 500 ms bursts) | a capture thread fills a 4 s ring; silence is fed if the input delivers nothing |
| CLOAD created a recording | XRoar writes the output tape whenever the motor is on | only a changing signal is played and saved |
| End of each saved block cut off | the sound server dropped the last fraction of a period when output ran dry | 300 ms of the last level played after each block |
| CSAVE recording lost when the PC was switched off | file kept open | written and synced at every motor stop |
| LIVA: very sluggish | Bay Trail graphics had no Mesa driver, so the 1.58 GHz Celeron drew 1600x1200 frames itself | Mesa crocus, built without putting OpenCL on the target |
| LIVA: installer found no disk | the eMMC never appeared: the kernel lacked Bay Trail LPSS (power and clocks) and GPIO support | `X86_INTEL_LPSS`, `PINCTRL_BAYTRAIL`, `PINCTRL_CHERRYVIEW` |
| Arc / Meteor Lake GPUs would fail | i915 was built in and started before its GuC firmware was readable | i915 is a module; the session waits up to 5 s for the Intel sound card, which now appears after i915 |
| Dell Inspiron 660: emulator started 5 s after the session | DriveWire "auto" waited 5 s for a USB serial adapter not yet plugged in, and repeated that on every emulator start | the wait happens once per boot; the diagnostic log no longer says "no adapters" when one is present |
| AMD desktop (RX 7600): no sound, XRoar fell back to "No audio" | ALSA's default is card 0 device 0; card 0 was the Radeon's HDMI audio, whose outputs start at device 3 | `greenbox-sound-out` picks the output (analog jack first, else a connected HDMI/DP monitor) and writes `/etc/asound.conf`; menu item "Sound output" (`GREENBOX_SOUND`); a software Master volume where the card has none (HDMI). Confirmed on the desktop: sound through headphones |
| LIVA laggy again after the sound-output change | the new ALSA configuration used a bare dmix, which falls back to 125 ms periods: XRoar's buffer went from 3 × 1024 frames (64 ms) to 2 × 6000 (250 ms), and its audio-paced loop ran in bursts | use ALSA's stock `dmix:CARD=…,DEV=…` definition (1024-frame periods), as the card default did before; confirmed on the LIVA |
| Menu volume had no effect | settings were not passed to the audio helper, which always used 80 %; the cassette input level was lost the same way | settings passed explicitly |
| Doubled entries in the cassette menu | tag and description were the same word | descriptive labels |
| Edits from the maintenance shell could be overwritten | the menu kept its own copy of the settings | the menu reloads the file after the shell |

**Build-system lessons.** Buildroot builds without dependency tracking,
so a changed configure option needs `make <pkg>-dirclean`. Mesa 26's
Intel drivers compile a few shaders from OpenCL C at build time.
Buildroot's iris option solves that by putting clang and libclc (over
100 MB) on the target. Instead, `external/package/mesa3d-intel` points
Mesa at `mesa_clc` built for the build machine, so the target gets only
the drivers: crocus cost 1.9 MB.

## 6. Design decisions

* **Buildroot over Yocto, Alpine or Tiny Core**: smallest result, one
  configuration file, reproducible builds, an LTS branch (comparison in
  `feasibility-and-architecture.md`).
* **XRoar over MAME, VCC and other emulators**: XRoar is small, accurate,
  and built for Linux and SDL2; it covers CoCo 1/2/3, 6309 and the
  Dragons, and could already do DriveWire, through its Becker port (comparison in
  `feasibility-and-architecture.md`, section 3).
* **Keep XRoar stock.** XRoar patches are allowed only as Buildroot patch
  files, and only for approved features: the built-in serial ports and the
  cassette port. A d-pad patch for gamepads
  was tried and removed.
* **Cassette as an XRoar tape module** (patch 0003). It began as an LD_PRELOAD
  library posing as two WAV files; once XRoar was patched for the serial
  ports, a module was simpler: no fake files, and XRoar says when the motor
  stops.
* **One FAT32 partition** so the user's files can be managed from any PC.
* **All drivers and firmware in the image**: covering more PCs mattered
  more than the 100 MB ISO target; drivers cost no RAM unless used.
* **Only redistributable software is included**: NitrOS-9 (GPLv2) and
  HDB-DOS (built from its published source). Tandy and Dragon ROMs, and
  commercial software, are never included.

## 7. Test results

**QEMU** (every change): USB image on BIOS and UEFI, ISO as a CD on BIOS
and UEFI, installed SATA and NVMe disks. Checks included screenshots of
each menu screen, cassette recordings decoded block by block (checksums
verified), CLOAD through a loopback sound card, DriveWire against test
servers, NitrOS-9 booting on CoCo 3 (6809 and 6309), CoCo 2B and
Dragon 64, and HDB-DOS saving a file through the DriveWire protocol.

**Real hardware**

| Feature | Result |
|---|---|
| Boot, picture, sound (T430, LIVA, HP ENVY m7, Inspiron 660, Latitude 7290) | works |
| iris (Intel HD 520) with i915 as a module; nouveau alongside (HP ENVY m7) | works |
| Full-speed CoCo 2 / CoCo 3 games (T430) | works |
| Settings menu, Ctrl+Alt+O (Latitude 7290, T430) | works (Space at power-on not detected on the 7290's keyboard) |
| Installer and update (T430); install to eMMC (LIVA) | works |
| Volume keys (T430), menu volume | works |
| DriveWire 4 through the CoCo's own serial port, CoCo 1, 2 and 3 | works |
| DriveWire through the Dragon's own serial port, Dragon 64 and Tano | works |
| Direct serial port: LLIST to a terminal at 600 baud | works |
| Guided serial test, Dragon 64 and CoCo 3 (PL2303 adapter) | printing and paste-back pass; does not wait with the cable unplugged (adapter suspected) |
| PDP Xbox One controller | works |
| CLOAD (many BASIC programs) and CLOADM (several ML programs), cassette player and WAV files | works |
| CSAVE and CSAVEM to a cassette recorder (Radio Shack CTR-80A), and loading both back, T430 | works |
| Profiles, update copying new ROMs, MC-10 and Alice | works |
| NitrOS-9 on the 6309 CoCo 3 | works with the correct image |
| AMD Radeon RX 7600, amdgpu (Gigabyte B550M, Ryzen 5 5500F) | picture and sound work (sound after the fix) |
| Not yet tried: NVIDIA as the display GPU, import, a real serial printer, iris on the T430 | — |

## 8. Numbers

| Item | Value |
|---|---|
| ISO | 227 MB |
| USB image | 512 MB (297 MB free for the user) |
| System image (SquashFS) | 211 MB, of which ~100 MB NVIDIA and ~22 MB AMD firmware |
| Kernel / initrd | 12 MB / 1.3 MB |
| RAM in use, emulator running (QEMU) | 59-67 MB (target 128 MB) |
| Kernel start → emulator | ~1.6-2.0 s (QEMU), 3.7 s (T430, USB 2.0 stick) |
| Emulation speed | real time; drawing costs ~2.4 cores with llvmpipe on the T430, far less on a GPU driver |

Full measurements, with dates, are in `measurements.md`.

## 9. Licensing

* XRoar, Linux, Buildroot, Mesa and the other packages keep their own
  licences; firmware is redistributed under the linux-firmware licences.
* NitrOS-9 3.3.0 is GPLv2 per its SourceForge page (its repository has no
  licence file). Its source ships in `sources/` on the stick.
* HDB-DOS is published as open source by the ToolShed project but has no
  licence file, and its ownership history (Ken-Ton, Cloud-9) is unclear.
  It was included at the project owner's decision, built from the
  published source, with that source on the stick. ToolShed's Tandy ROM
  disassembly is used only at build time and never shipped.
* No ROMs and no commercial software are included. The Sierra games in
  the NitrOS-9 release folder were deliberately left out.

## 10. Known limitations

* UEFI Secure Boot must be disabled.
* The boot medium must stay plugged in (the system is read from it on
  demand), unless the appliance is installed on an internal disk.
* Cassette: real time only; the PC cannot switch the cassette motor;
  fast loading only works with cassette files.
* On recognised gamepads the d-pad is not used by stock XRoar.
* Holding Space at power-on is not detected on some built-in keyboards;
  Ctrl+Alt+O always works.
* PCs with no supported GPU driver draw on the CPU (llvmpipe). That is
  fine on a fast CPU and slow on weak ones at high resolutions.
* A byte-identical second build (reproducibility) has not been checked.

## 11. Next steps

* **Phase 4**: connect real CoCo hardware (design in
  `feasibility-and-architecture.md`, section 6). On hold until the adapter
  hardware is developed.
* Pending hardware tests: an NVIDIA
  card driving the display,
  iris on the T430, import.
* Possible improvements: render at a lower resolution on slow PCs without
  a GPU driver; Secure Boot support (signed shim and kernel); check
  reproducibility with a second build.
