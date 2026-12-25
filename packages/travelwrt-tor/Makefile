include $(TOPDIR)/rules.mk

PKG_NAME:=travelwrt-tor
include ../plus.mk
include $(INCLUDE_DIR)/package.mk

define Package/travelwrt-tor
  SECTION:=net
  CATEGORY:=Network
  TITLE:=Tor for all devices of TravelWrt, with its page
  DEPENDS:=+travelwrt +luci-app-travelwrt +tor +tor-geoip +curl +luci-base +rpcd
  EXTRA_DEPENDS:=travelwrt (>=$(PKG_VERSION))
  PKGARCH:=all
endef

define Package/travelwrt-tor/description
  TravelWrt > Tunnels, tab Tor (travelwrt-tor): TCP and DNS of the devices go through Tor,
  everything else is blocked. Off after the install.
endef

# on a running router: the stock Tor service (a second Tor) off, LuCI, rpcd and the firewall
# load the new files; ours starts only when it was switched on before (an upgrade)
define Package/travelwrt-tor/postinst
[ -n "$${IPKG_INSTROOT}" ] || {
	/etc/init.d/tor stop >/dev/null 2>&1
	/etc/init.d/tor disable 2>/dev/null
	rm -f /tmp/luci-indexcache.*
	rm -rf /tmp/luci-modulecache/
	/etc/init.d/rpcd reload 2>/dev/null
	fw4 -q reload
	[ "$$(uci -q get travelwrt.tor.enabled)" != 1 ] || { /etc/init.d/travelwrt-tor enable; /etc/init.d/travelwrt-tor restart; }
	exit 0
}
endef

# never leave the devices blocked behind
define Package/travelwrt-tor/prerm
#!/bin/sh
[ -n "$${IPKG_INSTROOT}" ] || [ "$$PKG_UPGRADE" = 1 ] || /usr/sbin/travelwrt-tor off >/dev/null 2>&1
exit 0
endef

define Build/Compile
endef

define Package/travelwrt-tor/install
	$(call Plus/InstallList,$(1))
endef

$(eval $(call BuildPackage,travelwrt-tor))
