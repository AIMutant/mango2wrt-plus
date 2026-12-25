include $(TOPDIR)/rules.mk

PKG_NAME:=travelwrt-openvpn
include ../plus.mk
include $(INCLUDE_DIR)/package.mk

define Package/travelwrt-openvpn
  SECTION:=net
  CATEGORY:=Network
  TITLE:=OpenVPN client as a tunnel of TravelWrt
  DEPENDS:=+travelwrt +luci-app-travelwrt +openvpn-openssl +resolveip
  EXTRA_DEPENDS:=travelwrt (>=$(PKG_VERSION))
  PKGARCH:=all
endef

define Package/travelwrt-openvpn/description
  OpenVPN under TravelWrt > Tunnels: the slide switch, the kill switch and the DNS handling work
  with it as with WireGuard.
endef

# netifd learns new protocols only when it starts
define Package/travelwrt-openvpn/postinst
[ -n "$${IPKG_INSTROOT}" ] || {
	rm -f /tmp/luci-indexcache.*
	rm -rf /tmp/luci-modulecache/
	/etc/init.d/network restart
	/etc/init.d/rpcd reload 2>/dev/null
	exit 0
}
endef

# the interface goes with the package
define Package/travelwrt-openvpn/prerm
#!/bin/sh
[ -n "$${IPKG_INSTROOT}" ] || [ "$$PKG_UPGRADE" = 1 ] || /usr/sbin/travelwrt-tunnel purge openvpn >/dev/null 2>&1
exit 0
endef

define Build/Compile
endef

define Package/travelwrt-openvpn/install
	$(call Plus/InstallList,$(1))
endef

$(eval $(call BuildPackage,travelwrt-openvpn))
