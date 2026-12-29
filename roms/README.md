# User-supplied ROM images

Color Computer ROMs are copyrighted and are **not** part of this project.

Two ways to provide your own:

1. **At run time (recommended):** create a FAT32/exFAT/ext4 volume labelled
   `GBOXDATA` (USB stick or spare partition) and put the files in `roms/`.
2. **At build time:** copy the files into this directory before `make`.
   They are baked into the image, so that ISO is for your personal use
   only and must not be distributed.

All file names, for every computer and for DriveWire, are listed in the main
[README](../README.md#files-you-need-to-add). The most common:

| File             | Contents                              | Machine        |
|------------------|---------------------------------------|----------------|
| `bas13.rom`      | Color BASIC 1.3 (also bas10–bas12)    | CoCo 1/2       |
| `extbas11.rom`   | Extended Color BASIC 1.1 (or 1.0)     | CoCo 1/2       |
| `disk11.rom`     | Disk Extended Color BASIC 1.1         | CoCo 1/2/3 FDC |
| `coco3.rom`      | Super Extended Color BASIC (NTSC)     | CoCo 3         |
| `coco3p.rom`     | Super Extended Color BASIC (PAL)      | CoCo 3 PAL     |
