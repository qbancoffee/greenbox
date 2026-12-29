################################################################################
#
# xroar
#
################################################################################

XROAR_VERSION = 1.13.1
XROAR_SITE = https://www.6809.org.uk/xroar/dl
XROAR_LICENSE = GPL-3.0+, LGPL-3.0+ (portalib)
XROAR_LICENSE_FILES = COPYING.GPL COPYING.LGPL
XROAR_DEPENDENCIES = sdl2 zlib host-pkgconf
# 0001-coco-built-in-serial-port.patch adds a source file to Makefile.am.
XROAR_AUTORECONF = YES

# Appliance build: SDL2 UI only, no desktop toolkits and no desktop OpenGL
# (SDL renders through GLES2/EGL on KMS), ALSA for audio.
# Note: XRoar's "dragon" machine arch covers Dragon *and* Tandy CoCo 1/2;
# "coco3" adds the CoCo 3. The 6309 CPU option is always built in.
XROAR_CONF_OPTS = \
	--with-sdl2 \
	--without-sdl3 \
	--without-gtk3 \
	--without-gtk2 \
	--without-gtkgl \
	--without-opengl \
	--without-pulse \
	--without-oss \
	--without-jack \
	--without-tre \
	--with-evdev \
	--with-joydev \
	--with-zlib \
	--enable-dragon \
	--enable-coco3 \
	--enable-mc10 \
	--enable-becker \
	--enable-gdb-target \
	--with-sdl-prefix=$(STAGING_DIR)/usr \
	--disable-sdltest

ifeq ($(BR2_PACKAGE_ALSA_LIB),y)
XROAR_DEPENDENCIES += alsa-lib
XROAR_CONF_OPTS += --with-alsa
else
XROAR_CONF_OPTS += --without-alsa
endif

ifeq ($(BR2_PACKAGE_LIBPNG),y)
XROAR_DEPENDENCIES += libpng
XROAR_CONF_OPTS += --with-libpng
else
XROAR_CONF_OPTS += --without-libpng
endif

ifeq ($(BR2_PACKAGE_LIBSNDFILE),y)
XROAR_DEPENDENCIES += libsndfile
XROAR_CONF_OPTS += --with-sndfile
else
XROAR_CONF_OPTS += --without-sndfile
endif

$(eval $(autotools-package))
