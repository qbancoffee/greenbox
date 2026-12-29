#!/bin/sh
# Assemble a hybrid ISO that boots on legacy BIOS and UEFI, from optical
# media or when written raw to a USB stick (dd / balenaEtcher / Rufus-DD).
#
#   BIOS, CD:   El Torito  -> GRUB i386-pc (cdboot.img + core)
#   BIOS, USB:  MBR        -> GRUB boot_hybrid.img -> same core
#   UEFI, CD:   El Torito  -> EFI system image -> GRUB x86_64-efi
#   UEFI, USB:  partition 2 (ESP, type 0xef) -> GRUB x86_64-efi
set -eu
BOARD_DIR="$(dirname "$0")"
STAGE="$BUILD_DIR/greenbox-iso"
ISO="$BINARIES_DIR/greenbox.iso"
EPOCH="${SOURCE_DATE_EPOCH:-$(date +%s)}"

BOOT_HYBRID=$(ls "$BUILD_DIR"/grub2-*/build-i386-pc/grub-core/boot_hybrid.img | head -n1)
[ -f "$BOOT_HYBRID" ] || { echo "boot_hybrid.img not found"; exit 1; }

rm -rf "$STAGE"
mkdir -p "$STAGE/boot/grub/i386-pc" "$STAGE/EFI/BOOT"

cp "$BINARIES_DIR/bzImage"           "$STAGE/boot/bzImage"
cp "$BOARD_DIR/grub.cfg"             "$STAGE/boot/grub/grub.cfg"
cp "$BINARIES_DIR/grub-eltorito.img" "$STAGE/boot/grub/i386-pc/eltorito.img"
cp "$BINARIES_DIR/efi-part/EFI/BOOT/bootx64.efi" "$STAGE/EFI/BOOT/bootx64.efi"
echo "Bare-metal Color Computer appliance" > "$STAGE/boot/greenbox"

# System image: Buildroot's SquashFS of the target filesystem.
cp "$BINARIES_DIR/rootfs.squashfs" "$STAGE/boot/rootfs.sqfs"

# Initrd (~3 MB): BusyBox, its libraries, i915 display firmware (requested
# by the built-in i915 driver before the real root is up) and the init
# script that mounts boot/rootfs.sqfs. Packed with the kernel's own
# gen_init_cpio, so device nodes need no root privileges.
INITRD_DIR="$BUILD_DIR/greenbox-initrd"
rm -rf "$INITRD_DIR"
mkdir -p "$INITRD_DIR/bin" "$INITRD_DIR/lib"
cp "$TARGET_DIR/bin/busybox" "$INITRD_DIR/bin/"
cp "$BOARD_DIR/initrd/init" "$INITRD_DIR/init"
READELF=$(ls "$HOST_DIR"/bin/x86_64*-readelf | head -n1)
copy_libs() {
	for lib in $("$READELF" -d "$1" | sed -n 's/.*NEEDED.*\[\(.*\)\]/\1/p'); do
		[ -e "$INITRD_DIR/lib/$lib" ] && continue
		cp -L "$TARGET_DIR/lib/$lib" "$INITRD_DIR/lib/$lib" 2>/dev/null ||
			cp -L "$TARGET_DIR/usr/lib/$lib" "$INITRD_DIR/lib/$lib"
		copy_libs "$INITRD_DIR/lib/$lib"
	done
}
copy_libs "$INITRD_DIR/bin/busybox"
cp -L "$TARGET_DIR/lib/ld-linux-x86-64.so.2" "$INITRD_DIR/lib/"
LINUX_SRC=$(ls -d "$BUILD_DIR"/linux-[0-9]* | head -n1)
cc -O2 -o "$BUILD_DIR/gen_init_cpio" "$LINUX_SRC/usr/gen_init_cpio.c"
{
	echo "dir /dev 0755 0 0"
	echo "nod /dev/console 0600 0 0 c 5 1"
	echo "nod /dev/null 0666 0 0 c 1 3"
	echo "slink /lib64 lib 0777 0 0"
	for d in proc sys medium lower rw newroot; do echo "dir /$d 0755 0 0"; done
	(cd "$INITRD_DIR" && find . -mindepth 1 | sort) | while read -r f; do
		p=${f#.}
		if [ -L "$INITRD_DIR$p" ]; then
			echo "slink $p $(readlink "$INITRD_DIR$p") 0777 0 0"
		elif [ -d "$INITRD_DIR$p" ]; then
			echo "dir $p 0755 0 0"
		else
			echo "file $p $INITRD_DIR$p $(stat -c %a "$INITRD_DIR$p") 0 0"
		fi
	done
	echo "slink /bin/sh busybox 0777 0 0"    # /init's interpreter
} > "$BUILD_DIR/greenbox-initrd.list"
KBUILD_BUILD_TIMESTAMP="@$EPOCH" "$BUILD_DIR/gen_init_cpio" -t "$EPOCH" "$BUILD_DIR/greenbox-initrd.list" |
	"$HOST_DIR/bin/zstd" -19 -q -f -o "$BINARIES_DIR/initrd.img"
cp "$BINARIES_DIR/initrd.img" "$STAGE/boot/initrd.img"

# EFI system partition image (FAT) holding the same GRUB EFI binary.
EFI_IMG="$STAGE/efi.img"
EFI_KB=$(( ( $(stat -c %s "$STAGE/EFI/BOOT/bootx64.efi") / 1024 ) + 512 ))
rm -f "$EFI_IMG"
"$HOST_DIR/sbin/mkfs.vfat" -C -n GBOXEFI -i 0c0c0c0c "$EFI_IMG" "$EFI_KB" >/dev/null
"$HOST_DIR/bin/mmd"   -i "$EFI_IMG" ::/EFI ::/EFI/BOOT
"$HOST_DIR/bin/mcopy" -m -i "$EFI_IMG" "$STAGE/EFI/BOOT/bootx64.efi" ::/EFI/BOOT/

find "$STAGE" -exec touch -h -d "@$EPOCH" {} +

ISO_DATE=$(date -u -d "@$EPOCH" +%Y%m%d%H%M%S00)
"$HOST_DIR/bin/xorriso" -as mkisofs \
	-iso-level 3 -full-iso9660-filenames -J -R \
	-volid GREENBOX \
	--modification-date="$ISO_DATE" \
	-b boot/grub/i386-pc/eltorito.img -no-emul-boot \
	-boot-load-size 4 -boot-info-table --grub2-boot-info \
	--grub2-mbr "$BOOT_HYBRID" \
	-apm-block-size 2048 \
	--efi-boot efi.img -efi-boot-part --efi-boot-image \
	--protective-msdos-label \
	-o "$ISO" "$STAGE" 2>&1 | grep -v '^xorriso : UPDATE' || true

[ -s "$ISO" ] || { echo "ISO creation failed"; exit 1; }
echo ">>> greenbox: $(du -h "$ISO" | cut -f1)  $ISO"

###########################################################################
# Single-stick USB image: one FAT32 partition, label GBOXDATA, containing
# the boot files (hidden) plus roms/, disks/ and greenbox.env for the user.
# The system image (boot/rootfs.sqfs) is only ever read; the partition is
# written when the user saves to a disk image or edits settings.
###########################################################################
USB_IMG_MB="${GREENBOX_USB_IMAGE_MB:-512}"
VFAT="$BINARIES_DIR/gboxdata.vfat"
GRUB_BUILD=$(dirname "$BOOT_HYBRID")
cp "$GRUB_BUILD/boot.img" "$BINARIES_DIR/grub-boot.img"

rm -f "$VFAT"
# Partition starts at 1 MiB, so the filesystem is (image - 1 MiB).
"$HOST_DIR/sbin/mkfs.vfat" -F 32 -n GBOXDATA -i c0c0da7a -C "$VFAT" \
	$(( (USB_IMG_MB - 1) * 1024 )) >/dev/null
M="-i $VFAT"
NOTES="$BUILD_DIR/greenbox-notes"
rm -rf "$NOTES"
cp -r "$BOARD_DIR/gboxdata" "$NOTES"
[ -z "${GREENBOX_SHARE:-}" ] || sh "$BOARD_DIR/share-notes.sh" "$NOTES"
"$HOST_DIR/bin/mmd" $M ::/EFI ::/EFI/BOOT ::/boot ::/boot/grub ::/roms ::/disks
"$HOST_DIR/bin/mcopy" -m $M "$STAGE/EFI/BOOT/bootx64.efi" ::/EFI/BOOT/BOOTX64.EFI
"$HOST_DIR/bin/mcopy" -m $M "$STAGE/boot/bzImage" "$STAGE/boot/initrd.img" \
	"$STAGE/boot/rootfs.sqfs" "$STAGE/boot/greenbox" ::/boot/
"$HOST_DIR/bin/mcopy" -m $M "$STAGE/boot/grub/grub.cfg" ::/boot/grub/
"$HOST_DIR/bin/mcopy" -m $M "$NOTES/greenbox.env" ::/greenbox.env
"$HOST_DIR/bin/mcopy" -m $M "$NOTES/README.TXT" ::/README.TXT
"$HOST_DIR/bin/mcopy" -m $M "$NOTES/roms-README.TXT" ::/roms/README.TXT
# Free software that comes with the stick (package greenbox-free-disks).
EXTRA="$BINARIES_DIR/gboxdata-extra"
if [ -d "$EXTRA" ]; then
	"$HOST_DIR/bin/mmd" $M ::/disks/drivewire ::/sources
	"$HOST_DIR/bin/mcopy" -m $M "$EXTRA"/disks/*.dsk ::/disks/
	"$HOST_DIR/bin/mcopy" -m $M "$EXTRA"/disks/drivewire/* ::/disks/drivewire/
	for f in "$EXTRA"/sources/*; do
		case "${GREENBOX_SHARE:+share}/${f##*/}" in share/hdbdos-*) continue ;; esac
		"$HOST_DIR/bin/mcopy" -m $M "$f" ::/sources/
	done
	"$HOST_DIR/bin/mcopy" -D o -m $M "$NOTES/sources-README.TXT" ::/sources/README.TXT
fi
# Hide the system files so they are not deleted by accident from a PC.
"$HOST_DIR/bin/mattrib" $M +h +s ::/EFI ::/boot

GENIMAGE_TMP="$BUILD_DIR/genimage.tmp"
rm -rf "$GENIMAGE_TMP"
"$HOST_DIR/bin/genimage" \
	--rootpath "$TARGET_DIR" \
	--tmppath "$GENIMAGE_TMP" \
	--inputpath "$BINARIES_DIR" \
	--outputpath "$BINARIES_DIR" \
	--config "$BOARD_DIR/genimage-usb.cfg"
rm -f "$VFAT" "$BINARIES_DIR/grub-boot.img"
echo ">>> greenbox: USB image $(du -h --apparent-size "$BINARIES_DIR/greenbox-usb.img" | cut -f1)  $BINARIES_DIR/greenbox-usb.img"
echo ">>> greenbox: kernel $(du -h "$BINARIES_DIR/bzImage" | cut -f1), initrd $(du -h "$BINARIES_DIR/initrd.img" | cut -f1), system $(du -h "$BINARIES_DIR/rootfs.squashfs" | cut -f1)"
