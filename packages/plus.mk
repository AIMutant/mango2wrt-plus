# Shared by the packages of TravelWrt. Their files live in ../rootfs (one tree, as on the
# router, which the tests use); files.list of each package names the paths it installs from it.
#
# Version: from the release tag in MANGO2_PLUS_VERSION (v25.12.7-travelwrt.7-rc1 -> 25.12.7.7_rc1,
# v25.12.7-travelwrt.7 -> 25.12.7.7; earlier releases are -mg1300.N, the number goes on counting), so that apk upgrades from one release to the next, also when a
# new OpenWrt release starts again at -travelwrt.1 (25.12.7.1 > 25.12.6.3); 0 for a test build.

PLUS_ROOTFS:=$(CURDIR)/../../rootfs
PKG_VERSION:=$(shell printf '%s' '$(MANGO2_PLUS_VERSION)' | sed -En 's/^v([0-9.]+)-(mg1300|travelwrt)\.([0-9]+)-rc([0-9]+)$$/\1.\3_rc\4/p; s/^v([0-9.]+)-(mg1300|travelwrt)\.([0-9]+)$$/\1.\3/p')
ifeq ($(PKG_VERSION),)
  PKG_VERSION:=0
endif
PKG_RELEASE:=1
PKG_LICENSE:=GPL-2.0-only
PKG_MAINTAINER:=AI Mutant <126191985+AIMutant@users.noreply.github.com>

PLUS_FILES:=$(shell sed -e 's/[[:space:]]*\#.*//' -e '/^$$/d' $(CURDIR)/files.list)

# $(1): destination; the paths of files.list from ../rootfs, symlinks kept. Each package also
# names the release it comes from in /usr/share/mango2wrt-plus/<package>.version: the footer and
# travelwrt-diagnose show it, also after "apk upgrade" (/etc/mg1300_version is the image's)
define Plus/InstallList
	$(INSTALL_DIR) $(1)
	cd $(PLUS_ROOTFS) && tar -cf - $(PLUS_FILES) | tar -C $(1) -xf -
	if [ -n '$(MANGO2_PLUS_VERSION)' ]; then \
		$(INSTALL_DIR) $(1)/usr/share/mango2wrt-plus && \
		printf '%s\n' '$(MANGO2_PLUS_VERSION)' > $(1)/usr/share/mango2wrt-plus/$(PKG_NAME).version; \
	fi
endef
