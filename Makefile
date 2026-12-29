# GreenBox -- top-level build wrapper around Buildroot.
#
#   make            fetch Buildroot (pinned), configure, build the ISO
#   make share      images without ROMs or HDB-DOS, to give to others (build/share)
#   make sources    source code and licences to publish with those images
#   make qemu       boot the ISO in QEMU (legacy BIOS)
#   make qemu-efi   boot the ISO in QEMU (UEFI / OVMF)
#   make qemu-stick boot the single-USB-stick image in QEMU (UEFI)
#   make menuconfig / linux-menuconfig / busybox-menuconfig
#   make savedefconfig   write config changes back to external/configs
#   make clean      remove build output (keeps downloads)

BR_VERSION   := 2026.02.3
BR_URL       := https://gitlab.com/buildroot.org/buildroot.git
TOP          := $(CURDIR)
BR_DIR       := $(TOP)/build/buildroot
OUT_DIR      := $(TOP)/build/output
DL_DIR       := $(TOP)/build/dl
DEFCONFIG    := greenbox_x86_64_defconfig
ISO          := $(OUT_DIR)/images/greenbox.iso

BR_MAKE = $(MAKE) -C $(BR_DIR) O=$(OUT_DIR) BR2_EXTERNAL=$(TOP)/external BR2_DL_DIR=$(DL_DIR)

.PHONY: all iso share sources buildroot config menuconfig linux-menuconfig busybox-menuconfig rebuild-rootfs \
	savedefconfig qemu qemu-efi qemu-stick clean distclean help

all: iso

$(BR_DIR)/Makefile:
	git clone --depth 1 -b $(BR_VERSION) $(BR_URL) $(BR_DIR)

buildroot: $(BR_DIR)/Makefile

$(OUT_DIR)/.config: $(BR_DIR)/Makefile external/configs/$(DEFCONFIG)
	$(BR_MAKE) $(DEFCONFIG)

config: $(OUT_DIR)/.config

iso: $(OUT_DIR)/.config
	$(BR_MAKE)
	@ls -l $(ISO)

# Your own images are put back afterwards.
IMG_DIR    := $(OUT_DIR)/images
SHARE_DIR  := $(TOP)/build/share
IMAGE_FILES := greenbox.iso greenbox-usb.img
share: $(OUT_DIR)/.config
	mkdir -p $(SHARE_DIR)/mine
	for f in $(IMAGE_FILES); do [ ! -f $(IMG_DIR)/$$f ] || mv -n $(IMG_DIR)/$$f $(SHARE_DIR)/mine/; done
	GREENBOX_SHARE=1 $(BR_MAKE); s=$$?; \
	if [ $$s = 0 ]; then for f in $(IMAGE_FILES); do mv -f $(IMG_DIR)/$$f $(SHARE_DIR)/ || s=1; done; \
		sed 's/^greenbox //' $(OUT_DIR)/target/etc/greenbox-release > $(SHARE_DIR)/VERSION; fi; \
	for f in $(IMAGE_FILES); do [ ! -f $(SHARE_DIR)/mine/$$f ] || mv -f $(SHARE_DIR)/mine/$$f $(IMG_DIR)/; done; \
	rmdir $(SHARE_DIR)/mine; exit $$s
	@ls -l $(SHARE_DIR)

sources: $(OUT_DIR)/.config
	$(BR_MAKE) legal-info
	scripts/collect-sources.sh $(TOP)

menuconfig linux-menuconfig busybox-menuconfig: $(OUT_DIR)/.config
	$(BR_MAKE) $@

savedefconfig: $(OUT_DIR)/.config
	$(BR_MAKE) savedefconfig BR2_DEFCONFIG=$(TOP)/external/configs/$(DEFCONFIG)

# Rebuild only what the overlay/scripts affect (fast iteration on init files)
rebuild-rootfs: $(OUT_DIR)/.config
	$(BR_MAKE) linux-rebuild all

qemu:
	scripts/run-qemu.sh bios $(ISO)

qemu-efi:
	scripts/run-qemu.sh efi $(ISO)

qemu-stick:
	scripts/run-qemu.sh stick-efi

clean:
	rm -rf $(OUT_DIR)

distclean:
	rm -rf $(TOP)/build

help:
	@sed -n '2,13p' Makefile
