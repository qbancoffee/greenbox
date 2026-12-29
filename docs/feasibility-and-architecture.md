# Feasibility Assessment and Software Architecture

**Bottom line: feasible.** Every part needed for Phase 1 already exists as
mature open-source software. The work is mostly integration and making it
boot fast. The real risks are hardware breadth (GPU drivers and firmware
make the image bigger) and, much later, the timing-sensitive interface to
real Color Computer hardware in Phase 4.

Recommended stack:

| Layer          | Choice                                   | Why (short) |
|----------------|------------------------------------------|-------------|
| Build system   | **Buildroot 2026.02 LTS** (BR2_EXTERNAL) | Small, reproducible, one config file, a long-term-support branch |
| Toolchain      | Bootlin prebuilt glibc x86-64            | Builds faster; SDL2/Mesa expect glibc |
| Kernel         | Linux 6.18 LTS, `x86_64_defconfig` + fragment | Wide hardware support, maintained upstream |
| Init           | BusyBox init + eudev                     | About 3 services. eudev gives SDL hotplug for keyboards and pads |
| Root FS        | read-only zstd SquashFS on the medium + tmpfs overlay (Phase 2; Phase 1 used an initramfs in RAM) | Read-only, runs from RAM, can't be corrupted by power loss, one file to boot |
| Bootloader     | GRUB 2 (i386-pc + x86_64-efi), hybrid ISO | One image for CD and USB, on BIOS and UEFI |
| Emulator       | **XRoar 1.13**                           | See §3 |
| Video          | SDL2 → KMS/DRM → GBM/EGL/GLES2 (Mesa)    | Full screen with no X11 or Wayland |
| Audio          | ALSA                                     | Lowest latency, no sound daemon |

---

## 1. Base operating system

| Option | Strengths | Weaknesses | Verdict |
|---|---|---|---|
| **Buildroot** | Smallest output. One `defconfig` fully describes the system. Builds are reproducible (`BR2_REPRODUCIBLE`). Packages SDL2, Mesa, GRUB, eudev and ALSA out of the box. Simple Make/Kconfig. External tree keeps project files out of the upstream tree. LTS branch. | No package manager on the target: updates replace the whole image, which suits an appliance. Changing toolchain settings means a full rebuild. | **Selected** |
| Yocto Project | Industrial strength, layers, SDKs, package feeds, OTA frameworks (RAUC, Mender) | Steep learning curve. Builds take hours and 50+ GB. Too much for one appliance image. | Too heavy for this team size |
| Alpine Linux | musl and BusyBox, small, `apk`, easy to prototype | It's a general-purpose distro, so it must be stripped down (the brief advises against that). The kernel config is generic. Making it reproducible is harder. | Good for quick experiments only |
| Tiny Core Linux | Very small, boots from RAM | Unusual extension format. Old userland. Hard to keep a modern Mesa/SDL stack in it. Not reproducible. | Not recommended |
| Custom (LFS-style) | Full control | You maintain every package and security fix yourself | Buildroot already gives this control without that cost |

Buildroot gives the best balance, as the brief suggested. It matches the
appliance model: one image, rebuilt as a whole, no runtime package
management.

## 2. Boot process

```
firmware (BIOS/UEFI) ─► GRUB (hidden menu, timeout 0)
   ─► bzImage + initrd.img (1.3 MB: BusyBox + init script)
   ─► initrd finds the medium, mounts boot/rootfs.sqfs + tmpfs overlay, switch_root
   ─► BusyBox init ─► udevd (coldplug) ─► greenbox-session on tty1
   ─► XRoar -fs  (SDL2 / KMS)
```

* **GRUB** shows no menu. Holding **Shift** at power-on opens a menu with
  *verbose boot*, *maintenance shell* and *safe graphics* (`nomodeset`,
  which uses only the firmware framebuffer through simpledrm).
* **Kernel**: `quiet loglevel=0 vt.global_cursor_default=0`, no boot logo.
  Storage, USB, HID, HD audio and USB serial are built in; GPU drivers are
  modules loaded by udev from the SquashFS root (they need firmware from
  it), with simpledrm showing the picture until then.
* **Userland**: syslog, klogd, seedrng and the network service are removed.
  The emulator starts directly from `inittab`. There is no getty or login
  on the display. A diagnostic login runs on `ttyS0` only.
* **Target**: under 5 s from bootloader to emulator is realistic. GRUB
  reads only the 13 MB kernel and 1.4 MB initrd; the system image is read
  on demand, and udev coldplug plus starting XRoar takes a few hundred ms.
  Measured numbers go in `docs/measurements.md`.

Further optimisations for Phase 2: replace `udevadm settle` with
event-driven startup, try `lz4` instead of `zstd` (bigger but faster to
decompress), defer probing of devices that aren't needed (`async` probe),
and `initcall_debug` profiling.

## 3. Emulator selection

| Criterion | **XRoar** | MAME | VCC / others |
|---|---|---|---|
| CoCo 1/2/3 | Yes (plus Dragon, MC-10) | Yes | VCC: CoCo 3 only; others incomplete |
| 6809 / 6309 | Both (`coco3h` = 6309 CoCo 3) | Both | VCC: both |
| Accuracy | Very high, cycle-accurate VDG/GIME work | High | Good |
| Codebase | ~100 kLOC of focused C, one maintainer, active | Millions of LOC, huge framework | VCC is Windows/Win32 only |
| External hardware hooks | Becker port (DriveWire over TCP), cartridge abstraction, joystick modules, all small and easy to patch | Slot/device framework is powerful but deep | — |
| Dependencies | SDL2 (or GTK), ALSA, zlib: tiny | Qt/SDL, large C++ build, ~300 MB binary for all drivers (can be trimmed to a subset) | Win32 |
| Runs without a desktop | Yes: SDL2 on KMS/DRM | Yes (SDL), but heavy | No |
| License | GPL-3.0+ | GPL-2.0+ / BSD-3 | GPL-3.0 |

**XRoar is the foundation.** It is accurate, small and dedicated to the
6809 machines, and its code is simple enough to extend with the hardware
library (§6). MAME stays useful as a reference for checking accuracy.

ROMs: none are shipped. The user supplies them through a `GBOXDATA`
volume, or at build time (for personal images only). See `roms/README.md`.

## 4. Graphics and audio

* **KMS/DRM through SDL2's `kmsdrm` backend** needs GBM and EGL, so Mesa is
  included, built with only GBM, EGL and GLES2. Phase 1 drivers:
  `llvmpipe`/`kms_swrast`, which renders on the CPU on *any* KMS device
  (Intel, AMD, NVIDIA, QEMU, simpledrm), and `virgl` for QEMU with GL.
  The kernel KMS driver still handles modesetting and page flips on the
  real GPU.
  *Measured lesson:* the first Phase 1 build used `softpipe` to avoid
  building LLVM. It ran XRoar about 14× too slowly (about 230 ms per frame).
  `llvmpipe` (LLVM JIT, multithreaded) runs it in real time, at a cost of
  about 70 MB for libLLVM. Since LLVM is now in the image, the hardware
  drivers (`iris`, `crocus`, `radeonsi`) become possible additions in
  Phase 2.
* **Linux framebuffer (fbdev)** is not an option: SDL2 dropped its fbcon
  driver, and fbdev has no vsync or page flipping.
* **Display outputs**: HDMI, DisplayPort and VGA all come from the KMS
  driver. Scaling and aspect ratio come from XRoar (`-vo-picture`, GL
  filter). CRT effects come from XRoar's cross-colour renderers (`-ccr`);
  a shader pipeline is a later option.
* **Audio**: ALSA directly, 40 ms buffer by default. Card selection is
  through `ALSA_CARD` in `greenbox.env`.

## 5. Hardware compatibility

Phase 1 targets **x86-64 baseline** (no v2 or later instructions, so any
64-bit PC from about 2004 on). 32-bit i686 is a separate defconfig later
(Bootlin also has i686 toolchains). GRUB i386-pc already boots on old
BIOSes.

Built into the kernel: AHCI, NVMe, USB (xHCI, EHCI, OHCI, UHCI), usb-storage
and UAS, HDA (Realtek, Conexant, IDT, VIA, Analog Devices, Cirrus, HDMI),
USB audio, evdev, joydev, xpad, Sony, Nintendo, Steam and generic HID
pads, 8250 UARTs, FTDI, PL2303, CP210x, CH341 and CDC-ACM.

**Lesson from the first real machine (ThinkPad T430, Ivy Bridge):** the
main display layer of Intel gen4-8 GPUs cannot show framebuffers that have
an alpha (transparency) channel. Stock SDL2's KMS/DRM backend always asks
for ARGB8888, so `drmModeSetCrtc` failed with EINVAL, and the screen stayed
black while XRoar ran. QEMU's virtual GPUs accept ARGB, which hid the bug.
The fix, `external/patches/sdl2/0001-kmsdrm-scan-out-XRGB8888.patch`,
uses XRGB8888, which every KMS driver supports. A second problem followed: with vsync
off, SDL requests async page flips whenever the driver advertises them, but
i915 before gen9 only flips *tiled* buffers asynchronously. llvmpipe's
linear buffers were refused with EINVAL on every frame. The first buffer
stayed on screen while it was being drawn into, giving rising tearing
bands, and nothing paced rendering, which starved audio.
`0002-kmsdrm-fall-back-to-synced-page-flips.patch` retries without the
async flag.

Third: SDL's KMS/DRM backend waits for the previous flip on every present,
even with vsync off. XRoar is paced by blocking ALSA writes (1024-frame,
21 ms periods, ~64 ms buffer). Whenever a frame missed a vblank, the wait
stalled emulation long enough to drain the buffer, and the sound card ran
dry about every 300 ms. `0003-kmsdrm-mailbox-present-with-swap-interval-0.patch`
drops the new frame when a flip is still pending (mailbox behaviour). This
was reproduced in QEMU with the `vkms` module, a virtual display with a
real 60 Hz vblank (`modprobe vkms`, no `-vga`), and llvmpipe slowed down
with `LP_NUM_THREADS=0`: 35-180 audio gaps per run before the patch, 0
after.
Testing on physical hardware is therefore essential: every new GPU family
should get a boot test, with `GBOXDATA/greenbox-log.txt` collected.

**GPU drivers (Phase 2).** Built in: simpledrm, bochs, virtio-gpu, qxl,
vmwgfx, cirrus, ast, mgag200. i915, xe, amdgpu, radeon, nouveau, gma500,
vboxvideo, hyperv_drm and udl are modules in the SquashFS root, with all
GPU firmware (AMD 110 MB, NVIDIA 154 MB, Intel 32 MB raw). udev loads the
matching driver at boot. i915 was built in until Arc/Meteor Lake support:
those need GuC firmware at probe, which is only readable once the root is
mounted. On Intel PCs the HD-audio card now appears after i915 loads
(deferred probe), so greenbox-session waits up to 5 s for it. Because the root is read from the medium on
demand, they cost no RAM on machines that do not use them, and a single
image covers every GPU. (Before the SquashFS root, they lived in a separate
`gpu.sqfs` loaded by a helper script.)

Mesa hardware drivers: i915 (gen2-3), crocus (gen4-7), iris (gen8+),
r300, r600, radeonsi, nouveau, svga and virgl. In Mesa 26, crocus and iris
compile a few helper shaders from OpenCL C at build time. That only needs
mesa_clc and vtn_bindgen2 on the build machine (host-mesa3d, with
-Dmesa-clc=system; see external/package/mesa3d-intel). Buildroot's iris
option would also put OpenCL (Clang + libclc, >100 MB) on the target, so
iris is added outside it. crocus was added because llvmpipe was too slow
on a Celeron N2807 (ECS LIVA, Bay Trail) at 1600x1200; iris covers the
many weak gen8+ Atom/Celeron machines (Cherry Trail .. N100).

## 6. Hardware abstraction library (design for Phase 4)

```
             XRoar (patched with thin hooks)
                       │  C API: libcocohw
   ┌───────────────────┼─────────────────────────┐
   │ cart bus  │ joystick │ serial/bitbanger │ gpio/leds │
   └─────┬─────┴────┬─────┴────────┬─────────┴─────┬────┘
     backends:  virtual  │ USB-µC bridge │ FPGA bridge │ Linux tty/gpiochip
```

Principles:

1. **Emulator-agnostic C ABI**, for example `cocohw_open("cart0", ...)`,
   `cocohw_bus_read(dev, addr)` and `cocohw_poll(dev)`, with no XRoar types
   in the API. XRoar gets a small "external cartridge" and "external
   joystick" module that calls it.
2. **Leave timing to the hardware that has it.** USB full-speed has
   1 ms frames (high speed, 125 µs microframes), and Linux without
   real-time patches has ~100 µs of scheduling jitter. The 6809 bus cycle is
   ~1.1 µs (0.89 MHz) or ~0.56 µs (1.79 MHz). So **real-time bus cycles to
   a physical cartridge can't go over USB**. Options:
   * *ROM-style carts*: the adapter dumps the ROM once, and the emulator
     maps it locally. Easy, covers most game carts.
   * *I/O carts (FDC, sound, RS-232 Pak)*: an FPGA adapter runs the real
     bus at real speed, and the emulator exchanges higher-level
     transactions with it (register shadows, interrupt events) and only
     occasionally waits for it.
   * *Joystick ports (analog)*: a microcontroller samples them with its ADC
     and streams over USB HID. 1 ms latency is fine.
   * *RS-232 / bitbanger*: map to a Linux tty and do byte-level timing on
     the host. Real bit-bang timing needs the microcontroller.
3. **Voltage levels**: the CoCo is 5 V TTL. FPGAs and most current
   microcontrollers are 3.3 V, so level shifters such as 74LVC245 or TXB
   parts (direction-controlled for the data bus) are required.
4. Backends are plug-ins (`dlopen`) so they can be tested in QEMU with a
   virtual loopback backend.

## 7. Storage and persistence (plan)

* **Phase 1:** the system ran entirely from an initramfs in RAM.
* **Phase 2 (done):** the system is `boot/rootfs.sqfs` on the medium.
  `board/greenbox/initrd/init` mounts it read-only (ISO 9660 / FAT media only,
  so internal disks are never written), with a tmpfs overlay on top, and
  moves the medium to `/media/boot`. On the single stick that FAT partition
  is also GBOXDATA: the initrd mounts it writable (`flush`) and
  `greenbox-mount-data` bind-mounts it at `/data`. The system image is never
  written, so power loss cannot corrupt it; the medium must stay plugged
  in.
* **Phase 3:** an installer adds a `GBOXDATA` partition after the ISO on a
  USB stick or disk. Also A/B system images for safe updates.

## 8. Configuration and maintenance

* `GBOXDATA/greenbox.env`: machine, extra XRoar arguments, audio card.
* `GBOXDATA/xroar.conf`: full XRoar configuration, which overrides
  `/etc/xroar/xroar.conf`.
* Shift at boot → GRUB menu → *Maintenance shell* (`greenbox.maint=1`).
* Phase 3 (started): the settings menu, `greenbox-menu` (dialog on tty1).
  Hold Space at power-on (`greenbox-keys held` at session start, no delay
  added), or press Ctrl+Alt+O while running: `greenbox-hotkey` runs `greenbox-keys
  watch` on the evdev keyboards, then stops XRoar and flags the session to
  open the menu before restarting it. Settings go back into greenbox.env, or
  into /run/greenbox-override.env on read-only media.
* Phase 3 (started): installer, `greenbox-install`, run from the menu (disk
  list → warning, default No → type ERASE → optional copy of ROMs/disks/
  settings). It writes GRUB's boot.img + core.img and a one-entry MBR
  partition table itself (no partitioning tool), formats FAT32 with
  mkfs.fat and adds an efibootmgr entry. Same layout as the stick, so the
  initrd, greenbox-mount-data and the menu need no special cases. To boot the
  right copy when several are attached, grub-early.cfg remembers the device
  GRUB was loaded from (`greenbox_boot`), grub.cfg prefers it and passes its
  FAT volume ID, and the initrd waits up to 5 s for that partition.
* Phase 3 (earlier plan): a text-mode configuration UI (dialog-style, or an XRoar-native
  menu overlay).

## 9. Build system

`make` → clones the pinned Buildroot tag → `greenbox_x86_64_defconfig`
(BR2_EXTERNAL) → hybrid ISO. Everything is version controlled under
`external/`. The download cache is in `build/dl` so rebuilds work
offline.

## 10. Risks

| Risk | Mitigation |
|---|---|
| GPU without a KMS driver or firmware in the image | simpledrm fallback (`nomodeset` entry). Phase 2 firmware variants |
| UEFI Secure Boot | Phase 1 requires Secure Boot off. Later: shim plus a signed GRUB, or document the MOK enrolment |
| HDMI audio chosen as the default card | `ALSA_CARD` override. Phase 2: auto-pick the analog output |
| RAM use as the image grows | Done: SquashFS root read on demand (Phase 2) |
| USB latency for physical peripherals | Timing-critical logic runs in the external adapter (§6) |
