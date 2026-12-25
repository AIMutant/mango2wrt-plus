include $(TOPDIR)/rules.mk

PKG_NAME:=luci-app-travelwrt
include ../plus.mk
include $(INCLUDE_DIR)/package.mk

define Package/luci-app-travelwrt
  SECTION:=luci
  CATEGORY:=LuCI
  SUBMENU:=3. Applications
  TITLE:=Start page, easy view and pages of TravelWrt
  DEPENDS:=+travelwrt +luci-base +rpcd +rpcd-mod-ucode
  EXTRA_DEPENDS:=travelwrt (>=$(PKG_VERSION))
  PKGARCH:=all
endef

define Package/luci-app-travelwrt/description
  Start page with tiles and Wi-Fi QR code, setup assistant, Wi-Fi uplink,
  VPN setup and switch, devices, guest Wi-Fi, more functions, diagnose,
  and the dashboard cards uplinks, VPN and finish setup.
endef

# on a running router (not in the ImageBuilder): LuCI and rpcd load the new pages, menus,
# ACLs and rpcd methods, as luci.mk does for LuCI's own packages
define Package/luci-app-travelwrt/postinst
[ -n "$${IPKG_INSTROOT}" ] || {
	rm -f /tmp/luci-indexcache.*
	rm -rf /tmp/luci-modulecache/
	/etc/init.d/rpcd reload 2>/dev/null
	exit 0
}
endef

define Build/Compile
endef

define Package/luci-app-travelwrt/install
	$(call Plus/InstallList,$(1))
endef

$(eval $(call BuildPackage,luci-app-travelwrt))
