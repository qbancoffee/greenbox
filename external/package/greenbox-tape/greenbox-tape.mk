################################################################################
#
# greenbox-tape
#
################################################################################

GREENBOX_TAPE_VERSION = 1.0
GREENBOX_TAPE_SITE = $(BR2_EXTERNAL_GREENBOX_PATH)/package/greenbox-tape/src
GREENBOX_TAPE_SITE_METHOD = local
GREENBOX_TAPE_LICENSE = GPL-3.0+
GREENBOX_TAPE_DEPENDENCIES = alsa-lib

define GREENBOX_TAPE_BUILD_CMDS
	$(TARGET_CC) $(TARGET_CFLAGS) $(TARGET_LDFLAGS) -Wall -Wextra -shared -fPIC \
		-o $(@D)/libgreenbox-tape.so $(@D)/greenbox-tape.c -lasound -ldl -lpthread
endef

define GREENBOX_TAPE_INSTALL_TARGET_CMDS
	$(INSTALL) -D -m 0755 $(@D)/libgreenbox-tape.so $(TARGET_DIR)/usr/lib/libgreenbox-tape.so
endef

$(eval $(generic-package))
