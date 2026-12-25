include $(TOPDIR)/rules.mk

PKG_NAME:=travelwrt-zerotier
include ../plus.mk
include $(INCLUDE_DIR)/package.mk

define Package/travelwrt-zerotier
  SECTION:=net
  CATEGORY:=Network
  TITLE:=ZeroTier networks in TravelWrt
  DEPENDS:=+travelwrt +luci-app-travelwrt +zerotier
  EXTRA_DEPENDS:=travelwrt (>=$(PKG_VERSION))
  PKGARCH:=all
endef

define Package/travelwrt-zerotier/description
  ZeroTier under TravelWrt > Tunnels: join a private network.
endef

define Package/travelwrt-zerotier/postinst
[ -n "$${IPKG_INSTROOT}" ] || {
	rm -f /tmp/luci-indexcache.*
	rm -rf /tmp/luci-modulecache/
	/etc/init.d/rpcd reload 2>/dev/null
	exit 0
}
endef

# leave the network with the package
define Package/travelwrt-zerotier/prerm
#!/bin/sh
[ -n "$${IPKG_INSTROOT}" ] || [ "$$PKG_UPGRADE" = 1 ] || /usr/sbin/travelwrt-tunnel purge zerotier >/dev/null 2>&1
exit 0
endef

define Build/Compile
endef

define Package/travelwrt-zerotier/install
	$(call Plus/InstallList,$(1))
endef

$(eval $(call BuildPackage,travelwrt-zerotier))
