################################################################################
#
# greenbox-serial
#
################################################################################

GREENBOX_SERIAL_VERSION = 1.0
GREENBOX_SERIAL_SITE = $(BR2_EXTERNAL_GREENBOX_PATH)/package/greenbox-serial/src
GREENBOX_SERIAL_SITE_METHOD = local
GREENBOX_SERIAL_LICENSE = GPL-3.0+

define GREENBOX_SERIAL_BUILD_CMDS
	$(TARGET_CC) $(TARGET_CFLAGS) $(TARGET_LDFLAGS) -Wall -Wextra -shared -fPIC \
		-o $(@D)/libgreenbox-print.so $(@D)/greenbox-print.c -ldl
endef

define GREENBOX_SERIAL_INSTALL_TARGET_CMDS
	$(INSTALL) -D -m 0755 $(@D)/libgreenbox-print.so $(TARGET_DIR)/usr/lib/libgreenbox-print.so
	$(INSTALL) -d $(TARGET_DIR)/usr/share/greenbox/serial-test
	$(INSTALL) -m 0644 $(GREENBOX_SERIAL_PKGDIR)/test/coco.bas $(GREENBOX_SERIAL_PKGDIR)/test/dragon.bas \
		$(TARGET_DIR)/usr/share/greenbox/serial-test/
endef

$(eval $(generic-package))
