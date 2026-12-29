#!/bin/sh
# Boot the appliance ISO in QEMU.
#   scripts/run-qemu.sh [bios|efi|usb-bios|usb-efi|stick-bios|stick-efi] [image]
#
#   bios/efi            ISO as a CD
#   usb-bios/usb-efi    ISO as a (read-only) USB stick
#   stick-bios/efi      single-stick image as a writable USB stick. Uses a
#                       working copy, build/qemu-stick.img, so you can add
#                       ROMs to it:  mcopy -i build/qemu-stick.img@@1M my.rom ::/roms/
# Extra QEMU options can be passed via QEMU_EXTRA, e.g. to attach a data
# disk with your ROMs (FAT image labelled GBOXDATA):
#   QEMU_EXTRA="-drive file=gboxdata.img,format=raw,if=virtio" scripts/run-qemu.sh
set -eu
MODE="${1:-bios}"
TOP="$(cd "$(dirname "$0")/.." && pwd)"
case "$MODE" in
stick-*)
	SRC="${2:-$TOP/build/output/images/greenbox-usb.img}"
	[ -f "$SRC" ] || { echo "Image not found: $SRC (run 'make' first)"; exit 1; }
	STICK="$TOP/build/qemu-stick.img"
	if [ ! -f "$STICK" ] || [ "$SRC" -nt "$STICK" ]; then
		echo "Creating fresh working copy $STICK"
		if [ -f "$STICK" ] && command -v mcopy >/dev/null; then
			# Keep the user's ROMs, disks and settings from the old copy.
			KEEP=$(mktemp -d)
			mcopy -s -n -i "$STICK@@1M" ::/roms ::/disks "$KEEP/" 2>/dev/null || true
			mcopy -n -i "$STICK@@1M" ::/greenbox.env ::/xroar.conf "$KEEP/" 2>/dev/null || true
			cp "$SRC" "$STICK"
			for f in roms disks greenbox.env xroar.conf; do
				[ -e "$KEEP/$f" ] && mcopy -s -o -i "$STICK@@1M" "$KEEP/$f" ::/
			done
			rm -rf "$KEEP"
			echo "  (kept your roms/, disks/ and settings from the previous copy)"
		else
			cp "$SRC" "$STICK"
		fi
	fi
	;;
*)
	ISO="${2:-$TOP/build/output/images/greenbox.iso}"
	[ -f "$ISO" ] || { echo "ISO not found: $ISO (run 'make' first)"; exit 1; }
	;;
esac

ACCEL="-accel tcg"
[ -w /dev/kvm ] && ACCEL="-accel kvm -cpu host"

case "$MODE" in
bios)     BOOT="-cdrom $ISO -boot order=d" ;;
efi)      BOOT="-cdrom $ISO -boot order=d" ; FW=1 ;;
usb-bios) BOOT="-drive if=none,id=stick,format=raw,readonly=on,file=$ISO -device usb-storage,drive=stick,bootindex=0" ;;
usb-efi)  BOOT="-drive if=none,id=stick,format=raw,readonly=on,file=$ISO -device usb-storage,drive=stick,bootindex=0" ; FW=1 ;;
stick-bios) BOOT="-drive if=none,id=stick,format=raw,file=$STICK -device usb-storage,drive=stick,bootindex=0" ;;
stick-efi)  BOOT="-drive if=none,id=stick,format=raw,file=$STICK -device usb-storage,drive=stick,bootindex=0" ; FW=1 ;;
*) echo "unknown mode $MODE"; exit 1 ;;
esac

FIRMWARE=""
if [ "${FW:-0}" = 1 ]; then
	CODE=/usr/share/OVMF/OVMF_CODE_4M.fd
	VARS_TEMPLATE=/usr/share/OVMF/OVMF_VARS_4M.fd
	VARS="${TMPDIR:-/tmp}/greenbox-ovmf-vars.fd"
	[ -f "$CODE" ] || { echo "OVMF not found (sudo apt install ovmf)"; exit 1; }
	cp "$VARS_TEMPLATE" "$VARS"
	FIRMWARE="-drive if=pflash,format=raw,readonly=on,file=$CODE -drive if=pflash,format=raw,file=$VARS"
fi

# A window needs QEMU's GUI backends (Ubuntu package qemu-system-gui).
DISPLAYS=$(qemu-system-x86_64 -display help 2>/dev/null)
if [ -z "${QEMU_DISPLAY:-}" ]; then
	for d in gtk sdl; do
		echo "$DISPLAYS" | grep -qx "$d" && { QEMU_DISPLAY=$d; break; }
	done
fi
if [ -z "${QEMU_DISPLAY:-}" ]; then
	echo "QEMU has no window backend installed. Run:"
	echo "    sudo apt install qemu-system-gui"
	exit 1
fi

# Pick the best audio backend this QEMU has.
if [ -z "${QEMU_AUDIO:-}" ]; then
	AUDIODEVS=$(qemu-system-x86_64 -audiodev help 2>/dev/null)
	for a in pipewire pa alsa none; do
		echo "$AUDIODEVS" | grep -qx "$a" && { QEMU_AUDIO=$a; break; }
	done
fi
AUDIO="-audiodev ${QEMU_AUDIO:-none},id=snd0 -device intel-hda -device hda-duplex,audiodev=snd0"

# shellcheck disable=SC2086
exec qemu-system-x86_64 \
	-machine q35 $ACCEL -smp 2 -m 512 \
	$FIRMWARE \
	-device qemu-xhci -device usb-kbd -device usb-tablet \
	-vga std -display "$QEMU_DISPLAY" \
	$AUDIO \
	$BOOT \
	-serial stdio \
	${QEMU_EXTRA:-}
