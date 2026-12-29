################################################################################
#
# greenbox-keys
#
################################################################################

GREENBOX_KEYS_VERSION = 1.0
GREENBOX_KEYS_SITE = $(BR2_EXTERNAL_GREENBOX_PATH)/package/greenbox-keys/src
GREENBOX_KEYS_SITE_METHOD = local
GREENBOX_KEYS_LICENSE = GPL-3.0+

define GREENBOX_KEYS_BUILD_CMDS
	$(TARGET_CC) $(TARGET_CFLAGS) $(TARGET_LDFLAGS) -Wall -o $(@D)/greenbox-keys $(@D)/greenbox-keys.c
endef

define GREENBOX_KEYS_INSTALL_TARGET_CMDS
	$(INSTALL) -D -m 0755 $(@D)/greenbox-keys $(TARGET_DIR)/usr/sbin/greenbox-keys
endef

$(eval $(generic-package))
