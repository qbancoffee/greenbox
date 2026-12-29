################################################################################
#
# linux-firmware-nvidia: NVIDIA firmware (GSP and signed falcon images) for
# nouveau. Buildroot's linux-firmware has no option for it; this adds the
# folder to the files it installs. GTX 16 / RTX 20 and newer need GSP for
# 3D, and the newest cards for display. ~150 MB raw, ~100 MB in the
# SquashFS. Not a package: included after linux-firmware.mk.
#
################################################################################

ifeq ($(BR2_PACKAGE_LINUX_FIRMWARE),y)
LINUX_FIRMWARE_DIRS += nvidia
LINUX_FIRMWARE_ALL_LICENSE_FILES += LICENCE.nvidia
endif
