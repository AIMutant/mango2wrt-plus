include $(TOPDIR)/rules.mk

PKG_NAME:=luci-app-travelwrt-sniffer
include ../plus.mk
include $(INCLUDE_DIR)/package.mk

define Package/luci-app-travelwrt-sniffer
  SECTION:=luci
  CATEGORY:=LuCI
  SUBMENU:=3. Applications
  TITLE:=Capture page for travelwrt-sniffer
  DEPENDS:=+travelwrt-sniffer +luci-base +rpcd
  EXTRA_DEPENDS:=travelwrt (>=$(PKG_VERSION))
  PKGARCH:=all
endef

define Package/luci-app-travelwrt-sniffer/description
  The page TravelWrt > Capture: start and stop a capture, download it.
endef

# on a running router (not in the ImageBuilder): LuCI and rpcd load the new pages, menus,
# ACLs and rpcd methods, as luci.mk does for LuCI's own packages
define Package/luci-app-travelwrt-sniffer/postinst
[ -n "$${IPKG_INSTROOT}" ] || {
	rm -f /tmp/luci-indexcache.*
	rm -rf /tmp/luci-modulecache/
	/etc/init.d/rpcd reload 2>/dev/null
	exit 0
}
endef

define Build/Compile
endef

define Package/luci-app-travelwrt-sniffer/install
	$(call Plus/InstallList,$(1))
endef

$(eval $(call BuildPackage,luci-app-travelwrt-sniffer))
