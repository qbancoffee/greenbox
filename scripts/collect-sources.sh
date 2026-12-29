#!/bin/sh
# make sources: collect the source code and licence texts that go with the
# images of "make share" into build/share/greenbox-sources-VERSION.tar.
#   collect-sources.sh TOP    (after "make legal-info" in Buildroot)
set -eu
TOP=$1
LEGAL=$TOP/build/output/legal-info
DL=$TOP/build/dl/bootlin-sources
SHARE=$TOP/build/share

# The version the images were built from, not the current one.
VERSION=$(cat "$SHARE/VERSION" 2>/dev/null) || { echo "Run \"make share\" first." >&2; exit 1; }
case $VERSION in
*-dirty|unversioned|'') echo "The images are from uncommitted files ($VERSION): commit, and \"make share\" again." >&2; exit 1 ;;
esac

# Source of the libraries in the ready-made toolchain (Bootlin 2025.08-1).
BOOTLIN=https://toolchains.bootlin.com/downloads/releases/sources
GLIBC=glibc-2.41-70-g1502c248d58cb99a203731707987a4342926e830
mkdir -p "$DL"
fetch() {
	[ -s "$DL/${1##*/}" ] && return
	curl -fL --retry 3 -o "$DL/part" "$BOOTLIN/$1" && mv "$DL/part" "$DL/${1##*/}"
}
[ -s "$TOP/build/dl/toolchain-external-bootlin/x86-64--glibc--stable-2025.08-1.tar.xz" ] ||
	{ echo "The toolchain has changed: update $0 and scripts/SOURCES.md." >&2; exit 1; }
fetch "$GLIBC/$GLIBC.tar.gz"
fetch gcc-final-14.3.0/gcc-14.3.0.tar.xz
for f in 0001-disable-split-stack-for-non-thread-builds.patch \
	0002-libsanitizer-also-undef-_TIME_BITS-in-sanitizer_proc.patch \
	0003-microblaze-add-atomic-test-and-set-support.patch series; do
	fetch "gcc-final-14.3.0/$f"
done
(cd "$DL" && sha256sum -c "$TOP/scripts/bootlin-sources.sha256")

NAME=greenbox-sources-$VERSION
W=$SHARE/$NAME
rm -rf "$W"
mkdir -p "$W/greenbox" "$W/buildroot" "$W/sources" "$W/toolchain"
git -C "$TOP" archive --prefix="greenbox-$VERSION/" "$VERSION" | gzip -9n > "$W/greenbox/greenbox-$VERSION.tar.gz"
BR=$(git -C "$TOP/build/buildroot" describe --tags --always)
git -C "$TOP/build/buildroot" archive --prefix="buildroot-$BR/" HEAD | gzip -9n > "$W/buildroot/buildroot-$BR.tar.gz"
cp "$DL"/* "$W/toolchain/"
for d in "$LEGAL"/sources/*; do
	case ${d##*/} in
	linux-firmware-*) ;;                # no source exists; licences below
	toolchain-external-*) ;;            # compiled; source in toolchain/
	greenbox-hdbdos-*) ;;               # not in the images; has Tandy's code
	greenbox-keys-*|greenbox-serial-*|greenbox-tape-*) ;;    # in greenbox/
	*) cp -rL "$d" "$W/sources/" ;;
	esac
done
rm -f "$W"/sources/greenbox-free-disks-*/*.zip    # compiled disk images
cp -r "$LEGAL/licenses" "$W/licenses"
grep -v greenbox-hdbdos "$LEGAL/manifest.csv" | sed "s:$TOP/::g" > "$W/manifest.csv"
cp "$TOP/scripts/SOURCES.md" "$W/README.md"
(cd "$W" && find . -type f ! -name SHA256SUMS | LC_ALL=C sort | xargs -d '\n' sha256sum > SHA256SUMS)
tar -C "$SHARE" --owner=0 --group=0 --numeric-owner --sort=name -cf "$SHARE/$NAME.tar" "$NAME"
rm -rf "$W"
ls -l "$SHARE"
