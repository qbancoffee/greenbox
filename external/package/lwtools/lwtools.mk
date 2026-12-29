################################################################################
#
# lwtools: 6809 assembler, used on the build machine only (HDB-DOS)
#
################################################################################

LWTOOLS_VERSION = 4.26
LWTOOLS_SITE = http://www.lwtools.ca/releases/lwtools
LWTOOLS_LICENSE = GPL-3.0
LWTOOLS_LICENSE_FILES = GPL3

define HOST_LWTOOLS_BUILD_CMDS
	$(HOST_MAKE_ENV) $(MAKE) -C $(@D) CC="$(HOSTCC)" lwasm/lwasm
endef

define HOST_LWTOOLS_INSTALL_CMDS
	$(INSTALL) -D -m 0755 $(@D)/lwasm/lwasm $(HOST_DIR)/bin/lwasm
endef

$(eval $(host-generic-package))
