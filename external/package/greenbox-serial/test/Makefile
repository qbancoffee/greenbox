# Builds the serial test programs, coco.bas and dragon.bas (needs lwasm).
# The results are kept in the source tree; the image build only copies them.
all: coco.bas dragon.bas

receive-coco.bin: receive.asm
	lwasm --raw -o $@ $<
receive-dragon.bin: receive.asm
	lwasm --raw -DDRAGON -o $@ $<

%.bas: %.head common.bas %.tail receive-%.bin
	{ cat $*.head common.bas $*.tail; \
	  od -An -v -tu1 -w16 receive-$*.bin | awk '{ gsub(/ +/, ","); sub(/^,/, ""); print 9000 + NR, "DATA", $$0 }'; \
	  echo "9999 DATA -1"; } > $@

clean:
	rm -f receive-coco.bin receive-dragon.bin
.PHONY: all clean
.PRECIOUS: receive-%.bin
