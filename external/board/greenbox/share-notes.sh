#!/bin/sh
# For "make share": change the notes in folder $1 to say that HDB-DOS is not
# included.
set -eu
cd "$1"
sed -i 's/HDB-DOS for it is built in\./Needs HDB-DOS, see roms\/README.TXT./' greenbox.env
sed -i -e 's/^\(  hdbdw3\*\.rom    HDB-DOS for DriveWire\):.*/\1, from the ToolShed project (not included):/' \
	-e 's/^ *a copy here is used instead of the built-in one$/                 hdbdw3cc1, cc2, cc3 = CoCo 1, 2, 3; hdbdw3dgnsy6551 = Dragon/' roms-README.TXT
[ ! -f sources-README.TXT ] || sed -i '/^  hdbdos-toolshed/,/^      https:/d' sources-README.TXT
