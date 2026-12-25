include $(TOPDIR)/rules.mk

PKG_NAME:=travelwrt-storage
include ../plus.mk
include $(INCLUDE_DIR)/package.mk

define Package/travelwrt-storage
  SECTION:=net
  CATEGORY:=Network
  TITLE:=USB storage for travelling: network share and upload in the browser
  DEPENDS:=+travelwrt +luci-app-travelwrt +block-mount +ksmbd-server +dufs +luci-base +rpcd
  EXTRA_DEPENDS:=travelwrt (>=$(PKG_VERSION))
  PKGARCH:=all
endef

define Package/travelwrt-storage/description
  TravelWrt > USB storage (travelwrt-storage): a drive at the router as SMB share and with an upload
  page in the browser, with a password of its own. Off after the install. The drivers for USB
  storage and the file systems are part of the images; elsewhere add kmod-usb-storage and
  kmod-fs-exfat, -vfat or -ext4.
endef

define Package/travelwrt-storage/postinst
[ -n "$${IPKG_INSTROOT}" ] || {
	rm -f /tmp/luci-indexcache.*
	rm -rf /tmp/luci-modulecache/
	/etc/init.d/rpcd reload 2>/dev/null
	/etc/init.d/travelwrt-storage enable
	/etc/init.d/travelwrt-storage start
	exit 0
}
endef

# nothing keeps being shared
define Package/travelwrt-storage/prerm
#!/bin/sh
[ -n "$${IPKG_INSTROOT}" ] || [ "$$PKG_UPGRADE" = 1 ] || {
	/usr/sbin/travelwrt-storage smb 0 >/dev/null 2>&1
	/usr/sbin/travelwrt-storage upload 0 >/dev/null 2>&1
	/usr/sbin/travelwrt-storage eject >/dev/null 2>&1
	/etc/init.d/travelwrt-storage disable
}
exit 0
endef

define Build/Compile
endef

define Package/travelwrt-storage/install
	$(call Plus/InstallList,$(1))
endef

$(eval $(call BuildPackage,travelwrt-storage))
