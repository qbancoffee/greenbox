# GreenBox: source code and licences

This is the source code of the free software in the GreenBox images with the
same version label, and the licence texts of everything in them.

* `greenbox/`: GreenBox itself: configuration, scripts, patches
* `buildroot/`: the build system
* `sources/`: one folder per program, with the patches applied to it
* `toolchain/`: the C and C++ system libraries (glibc, and libstdc++/libgcc
  from GCC)
* `licenses/`: licence texts, including those of the firmware (its origin and
  terms are listed in `linux-firmware-*/WHENCE`)
* `manifest.csv`: versions, licences and download addresses
* `SHA256SUMS`

To build GreenBox, unpack the archive in `greenbox/` on a Linux PC and run
`make share`. It downloads everything it needs by itself, so you do not have
to copy the other folders anywhere.

## Downloaded ready-made, not compiled

These are fetched by `make` too, and checked against known checksums. They are
not in this bundle, except for the NitrOS-9 source.

| What | Where from |
|---|---|
| Hardware firmware, for graphics (Intel, AMD, NVIDIA). The makers publish no source | `linux-firmware-20251011.tar.xz` from https://cdn.kernel.org/pub/linux/kernel/firmware/ |
| Compiler and system libraries (Bootlin toolchain) | `x86-64--glibc--stable-2025.08-1.tar.xz` from https://toolchains.bootlin.com/downloads/releases/toolchains/x86-64/tarballs/ (source: https://toolchains.bootlin.com/downloads/releases/sources/) |
| NitrOS-9 disk images | `nos9*.zip` from https://sourceforge.net/projects/nitros9/files/releases/v3.3.0/ (source: `nitros9-v3.3.0.tar.gz`, in `sources/`) |

The computers' ROMs are copyrighted and cannot be offered here; you supply
your own. The build also downloads ToolShed, for HDB-DOS, from
https://github.com/nitros9project/toolshed; `make share` leaves HDB-DOS out of
the images, so it is not in this bundle.
