################################################################################
#
# greenbox-hdbdos
#
# Only HDB-DOS itself is shipped. ToolShed's cocoroms/ folder holds Tandy's
# BASIC ROMs and their disassembly (Tandy's copyright): they are used here
# only to generate the table of ROM entry addresses HDB-DOS assembles
# against, and are neither installed nor put in the source tarball.
#
################################################################################

GREENBOX_HDBDOS_VERSION = 2.7.0
GREENBOX_HDBDOS_SITE = $(call github,nitros9project,toolshed,v$(GREENBOX_HDBDOS_VERSION))
GREENBOX_HDBDOS_LICENSE = HDB-DOS: published as open source by the ToolShed project (no licence file)
GREENBOX_HDBDOS_DEPENDENCIES = host-lwtools
GREENBOX_HDBDOS_INSTALL_IMAGES = YES

# DriveWire through the CoCo's own serial port: CoCo 1 (38400 baud), CoCo 2
# (57600), CoCo 3 (115200), Dragon 64 (19200).
GREENBOX_HDBDOS_ROMS = hdbdw3cc1.rom hdbdw3cc2.rom hdbdw3cc3.rom hdbdw3dgnsy6551.rom hdblba.rom
GREENBOX_HDBDOS_SRC_TAR = hdbdos-toolshed-$(GREENBOX_HDBDOS_VERSION)-src.tar.gz

define GREENBOX_HDBDOS_BUILD_CMDS
	cd $(@D)/cocoroms && $(HOST_DIR)/bin/lwasm --symbol-dump --no-output \
		equates.asm bas.asm extbas.asm > ecb_equates.asm
	$(MAKE) -C $(@D)/hdbdos \
		AS="$(HOST_DIR)/bin/lwasm -r --pragma=condundefzero,nodollarlocal,noindex0tonone" \
		$(GREENBOX_HDBDOS_ROMS)
	cd $(@D) && tar --sort=name --owner=0 --group=0 --numeric-owner \
		--mtime="2000-01-01 00:00Z" -czf $(GREENBOX_HDBDOS_SRC_TAR) \
		--exclude='*.rom' README.md hdbdos
endef

define GREENBOX_HDBDOS_INSTALL_TARGET_CMDS
	for r in $(GREENBOX_HDBDOS_ROMS); do \
		$(INSTALL) -D -m 0644 $(@D)/hdbdos/$$r $(TARGET_DIR)/usr/share/greenbox/roms/$$r; \
	done
endef

define GREENBOX_HDBDOS_INSTALL_IMAGES_CMDS
	mkdir -p $(BINARIES_DIR)/gboxdata-extra/sources
	cp $(@D)/$(GREENBOX_HDBDOS_SRC_TAR) $(BINARIES_DIR)/gboxdata-extra/sources/
endef

$(eval $(generic-package))
