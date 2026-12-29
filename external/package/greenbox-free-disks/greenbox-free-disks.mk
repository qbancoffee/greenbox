################################################################################
#
# greenbox-free-disks
#
# Freely redistributable software for the GBOXDATA stick. Nothing goes into
# the root filesystem: the files are staged in $(BINARIES_DIR)/gboxdata-extra
# and post-image.sh copies them onto the stick's FAT partition.
#
# Only software whose authors allow redistribution belongs here. The NitrOS-9
# release folder also holds commercial games (Sierra): those are left out.
#
################################################################################

GREENBOX_FREE_DISKS_VERSION = 3.3.0
GREENBOX_FREE_DISKS_SITE = https://downloads.sourceforge.net/project/nitros9/releases/v$(GREENBOX_FREE_DISKS_VERSION)
GREENBOX_FREE_DISKS_SOURCE = nitros9-v$(GREENBOX_FREE_DISKS_VERSION).tar.gz
GREENBOX_FREE_DISKS_LICENSE = GPL-2.0 (NitrOS-9)
GREENBOX_FREE_DISKS_INSTALL_TARGET = NO
GREENBOX_FREE_DISKS_INSTALL_IMAGES = YES

GREENBOX_FREE_DISKS_TAG = v030300
# zip name : boot image (floppy, disks/) : DriveWire image (disks/drivewire/);
# the images are named <zip name>_<suffix>.dsk
GREENBOX_FREE_DISKS_SETS = \
	nos96809l2$(GREENBOX_FREE_DISKS_TAG)coco3:80d:dw \
	nos96309l2$(GREENBOX_FREE_DISKS_TAG)coco3:80d:dw \
	nos96809l1$(GREENBOX_FREE_DISKS_TAG)coco1:80d:dw \
	nos96809l1$(GREENBOX_FREE_DISKS_TAG)coco2:80d:dw \
	nos96809l1$(GREENBOX_FREE_DISKS_TAG)coco2b:80d:dw \
	nos96809l1$(GREENBOX_FREE_DISKS_TAG)deluxe:80d:dw \
	nos96809l1$(GREENBOX_FREE_DISKS_TAG)d64:80d: \
	nos96809l1$(GREENBOX_FREE_DISKS_TAG)tano:80d: \
	nos96809l1$(GREENBOX_FREE_DISKS_TAG)dalpha:80d:

GREENBOX_FREE_DISKS_EXTRA_DOWNLOADS = \
	$(foreach s,$(GREENBOX_FREE_DISKS_SETS),$(firstword $(subst :, ,$(s))).zip)

# The source tarball stays packed: it is copied to the stick as it is.
define GREENBOX_FREE_DISKS_EXTRACT_CMDS
	rm -rf $(@D)/disks $(@D)/drivewire
	mkdir -p $(@D)/disks $(@D)/drivewire
	set -e; for s in $(GREENBOX_FREE_DISKS_SETS); do \
		zip=$${s%%:*}; r=$${s#*:}; boot=$${r%%:*}; dw=$${r#*:}; \
		$(UNZIP) -o -j -d $(@D)/disks $(GREENBOX_FREE_DISKS_DL_DIR)/$$zip.zip "$${zip}_$$boot.dsk"; \
		if [ -n "$$dw" ]; then \
			$(UNZIP) -o -j -d $(@D)/drivewire $(GREENBOX_FREE_DISKS_DL_DIR)/$$zip.zip "$${zip}_$$dw.dsk"; \
		fi; \
	done
endef

define GREENBOX_FREE_DISKS_INSTALL_IMAGES_CMDS
	rm -rf $(BINARIES_DIR)/gboxdata-extra/disks
	rm -f $(BINARIES_DIR)/gboxdata-extra/sources/nitros9-*
	mkdir -p $(BINARIES_DIR)/gboxdata-extra/disks/drivewire $(BINARIES_DIR)/gboxdata-extra/sources
	cp $(@D)/disks/*.dsk $(BINARIES_DIR)/gboxdata-extra/disks/
	cp $(@D)/drivewire/*.dsk $(BINARIES_DIR)/gboxdata-extra/disks/drivewire/
	cp $(BR2_EXTERNAL_GREENBOX_PATH)/package/greenbox-free-disks/drivewire-README.TXT \
		$(BINARIES_DIR)/gboxdata-extra/disks/drivewire/README.TXT
	cp $(GREENBOX_FREE_DISKS_DL_DIR)/$(GREENBOX_FREE_DISKS_SOURCE) $(BINARIES_DIR)/gboxdata-extra/sources/
endef

$(eval $(generic-package))
