#!/bin/sh
# Runs after the target filesystem is assembled, before images are made.
set -eu
TARGET_DIR="$1"
TOP="$BR2_EXTERNAL_GREENBOX_PATH/.."

# Services the appliance does not need on its boot path.
for s in S01syslogd S02klogd S20seedrng S40network S50crond; do
	rm -f "$TARGET_DIR/etc/init.d/$s"
done

# Templates for the user's files, used by the settings menu and installer.
for f in greenbox.env README.TXT roms-README.TXT; do
	install -D -m 0644 "$BR2_EXTERNAL_GREENBOX_PATH/board/greenbox/gboxdata/$f" "$TARGET_DIR/usr/share/greenbox/$f"
done

# "make share": an image to give to others. No ROMs, and no HDB-DOS: it has no
# licence, and much of it is identical to Tandy's Disk BASIC.
SHARE="${GREENBOX_SHARE:-}"
if [ -n "$SHARE" ]; then
	rm -rf "$TARGET_DIR/usr/share/greenbox/roms"
	sh "$BR2_EXTERNAL_GREENBOX_PATH/board/greenbox/share-notes.sh" "$TARGET_DIR/usr/share/greenbox"
fi

# Boot loader pieces for the installer (greenbox-install): GRUB's MBR code and
# BIOS core image, the UEFI loader and grub.cfg. Built before post-build.
BINARIES_DIR="${BINARIES_DIR:-$BASE_DIR/images}"
GRUB_PC_BOOT=$(ls "$BUILD_DIR"/grub2-*/build-i386-pc/grub-core/boot.img | head -n1)
install -D -m 0644 "$GRUB_PC_BOOT" "$TARGET_DIR/usr/share/greenbox/boot/boot.img"
install -D -m 0644 "$BINARIES_DIR/grub.img" "$TARGET_DIR/usr/share/greenbox/boot/core.img"
install -D -m 0644 "$BINARIES_DIR/efi-part/EFI/BOOT/bootx64.efi" "$TARGET_DIR/usr/share/greenbox/boot/BOOTX64.EFI"
install -D -m 0644 "$BR2_EXTERNAL_GREENBOX_PATH/board/greenbox/grub.cfg" "$TARGET_DIR/usr/share/greenbox/boot/grub.cfg"

# Files from earlier versions of the overlay (Buildroot copies the overlay
# but never deletes files that were removed from it).
rm -f "$TARGET_DIR/usr/sbin/greenbox-gpu" "$TARGET_DIR/etc/modprobe.d/greenbox-gpu.conf"

# GRUB drops a stub grub.cfg into the rootfs; the real one lives on the ISO.
rm -rf "$TARGET_DIR/boot"

# /data: the user's GBOXDATA volume. /media/boot: the boot medium, mounted
# by the initrd (it holds boot/rootfs.sqfs, so it stays mounted).
mkdir -p "$TARGET_DIR/data" "$TARGET_DIR/media/boot" "$TARGET_DIR/usr/share/xroar/roms"

# Optional: bake the developer's own ROM images into the image. They are
# copyrighted: an image built this way is for personal use only and must
# not be distributed. Directory is empty (and git-ignored) by default.
rm -f "$TARGET_DIR"/usr/share/xroar/roms/*
baked=0
for f in "$TOP"/roms/*.[rR][oO][mM]; do
	[ -z "$SHARE" ] || break
	[ -f "$f" ] || continue
	# Lower case: the emulator looks for exact names such as bas13.rom.
	install -m 0644 "$f" "$TARGET_DIR/usr/share/xroar/roms/$(basename "$f" | tr A-Z a-z)"
	baked=$((baked + 1))
done
[ $baked -eq 0 ] || echo ">>> greenbox: $baked ROM(s) from $TOP/roms built in (NOT for redistribution)"


# Unused, and they contain the path of the build directory.
rm -f "$TARGET_DIR/usr/bin/procan" "$TARGET_DIR"/usr/lib/libstdc++.so.*-gdb.py

# Unused bits that only cost image size.
rm -rf "$TARGET_DIR/usr/share/man" "$TARGET_DIR/usr/share/doc" \
	"$TARGET_DIR/usr/share/info" "$TARGET_DIR/usr/include"

# Build stamp
echo "greenbox $(cd "$TOP" && git describe --always --dirty 2>/dev/null || echo unversioned)" \
	> "$TARGET_DIR/etc/greenbox-release"
