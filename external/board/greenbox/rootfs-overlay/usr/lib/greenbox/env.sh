# Sourced by greenbox-session and greenbox-menu: load the settings, in order of
# precedence: built-in defaults, /etc/greenbox.env, the stick's greenbox.env (edited
# on any PC, so CR line endings are stripped), then settings made in the
# menu on a read-only medium (/run/greenbox-override.env, until power-off).
# Machines whose built-in serial port the emulator has (XRoar patches 0001,
# CoCo, and 0002, Dragon).
greenbox_has_serial() {
	case "$1" in coco*|deluxecoco|dragon64|tano|dragon200e) return 0 ;; esac
	return 1
}

# Of those, the ones that can use DriveWire (HDB-DOS stalls on the 200-E).
greenbox_has_drivewire() {
	case "$1" in coco*|deluxecoco|dragon64|tano) return 0 ;; esac
	return 1
}
greenbox_drivewire_on() {
	[ "${GREENBOX_DRIVEWIRE:-off}" != off ] && greenbox_has_drivewire "$XROAR_MACHINE"
}

# HDB-DOS for DriveWire over the machine's own serial port, and its speed, which
# the DriveWire server must be set to.
greenbox_drivewire_rom() {
	case "$1" in
	coco|cocous) echo hdbdw3cc1.rom ;;
	coco3*) echo hdbdw3cc3.rom ;;
	dragon64|tano) echo hdbdw3dgnsy6551.rom ;;
	*) echo hdbdw3cc2.rom ;;
	esac
}
greenbox_drivewire_baud() {
	case "$1" in
	coco|cocous) echo 38400 ;;
	coco3*) echo 115200 ;;
	dragon64|tano) echo 19200 ;;
	*) echo 57600 ;;
	esac
}

greenbox_load_env() {
	XROAR=/usr/bin/xroar
	XROAR_MACHINE=coco2bus
	XROAR_EXTRA_ARGS=
	ROMPATH=/data/roms:/usr/share/xroar/roms
	GREENBOX_DISK0=
	GREENBOX_PROFILE=
	GREENBOX_DRIVEWIRE=off
	GREENBOX_SERIAL=off
	GREENBOX_SERIAL_BAUD=9600
	GREENBOX_SOUND=auto
	GREENBOX_TAPE=off
	GREENBOX_TAPE_CARD=
	GREENBOX_TAPE_LEVEL=50
	GREENBOX_KBD_LANG=auto
	GREENBOX_KBD_LAYOUT=auto
	GREENBOX_KBD_TRANSLATE=off
	[ -r /etc/greenbox.env ] && . /etc/greenbox.env
	if [ -r /data/greenbox.env ]; then
		tr -d '\r' < /data/greenbox.env > /run/greenbox-user.env
		. /run/greenbox-user.env
	elif [ -r /data/coco.env ]; then
		# Settings from before the rename, on a medium that could not be
		# converted (read-only): read them with the new names.
		tr -d '\r' < /data/coco.env | sed 's/\bCOCO_/GREENBOX_/g' > /run/greenbox-user.env
		. /run/greenbox-user.env
	fi
	[ -r /run/greenbox-override.env ] && . /run/greenbox-override.env
	return 0
}
