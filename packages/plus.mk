# Shared by the packages of mango2wrt-plus. Their files live in ../rootfs (one tree, as on the
# router, which the tests use); files.list of each package names the paths it installs from it.
#
# Version: from the release tag in MANGO2_PLUS_VERSION (v25.12.6-mg1300.2-rc18 -> 2_rc18,
# v25.12.6-mg1300.2 -> 2), so that apk upgrades from one release to the next; 0 for a test build.

PLUS_ROOTFS:=$(CURDIR)/../../rootfs
PKG_VERSION:=$(shell printf '%s' '$(MANGO2_PLUS_VERSION)' | sed -En 's/^v[0-9.]+-mg1300\.([0-9]+)-rc([0-9]+)$$/\1_rc\2/p; s/^v[0-9.]+-mg1300\.([0-9]+)$$/\1/p')
ifeq ($(PKG_VERSION),)
  PKG_VERSION:=0
endif
PKG_RELEASE:=1
PKG_LICENSE:=GPL-2.0-only
PKG_MAINTAINER:=AI Mutant <126191985+AIMutant@users.noreply.github.com>

PLUS_FILES:=$(shell sed -e 's/[[:space:]]*\#.*//' -e '/^$$/d' $(CURDIR)/files.list)

# $(1): destination; the paths of files.list from ../rootfs, symlinks kept
define Plus/InstallList
	$(INSTALL_DIR) $(1)
	cd $(PLUS_ROOTFS) && tar -cf - $(PLUS_FILES) | tar -C $(1) -xf -
endef
