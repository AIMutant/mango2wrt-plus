include $(TOPDIR)/rules.mk

PKG_NAME:=travelwrt-openconnect
include ../plus.mk
include $(INCLUDE_DIR)/package.mk

define Package/travelwrt-openconnect
  SECTION:=net
  CATEGORY:=Network
  TITLE:=OpenConnect client as a tunnel of TravelWrt
  DEPENDS:=+travelwrt +luci-app-travelwrt +openconnect
  EXTRA_DEPENDS:=travelwrt (>=$(PKG_VERSION))
  PKGARCH:=all
endef

define Package/travelwrt-openconnect/description
  OpenConnect under TravelWrt > Tunnels: the slide switch, the kill switch and the DNS handling work
  with it as with WireGuard.
endef

# netifd learns new protocols only when it starts
define Package/travelwrt-openconnect/postinst
[ -n "$${IPKG_INSTROOT}" ] || {
	rm -f /tmp/luci-indexcache.*
	rm -rf /tmp/luci-modulecache/
	/etc/init.d/network restart
	/etc/init.d/rpcd reload 2>/dev/null
	exit 0
}
endef

# the interface goes with the package
define Package/travelwrt-openconnect/prerm
#!/bin/sh
[ -n "$${IPKG_INSTROOT}" ] || [ "$$PKG_UPGRADE" = 1 ] || /usr/sbin/travelwrt-tunnel purge openconnect >/dev/null 2>&1
exit 0
endef

define Build/Compile
endef

define Package/travelwrt-openconnect/install
	$(call Plus/InstallList,$(1))
endef

$(eval $(call BuildPackage,travelwrt-openconnect))
