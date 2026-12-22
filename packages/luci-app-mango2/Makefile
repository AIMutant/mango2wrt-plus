include $(TOPDIR)/rules.mk

PKG_NAME:=luci-app-mango2
include ../plus.mk
include $(INCLUDE_DIR)/package.mk

define Package/luci-app-mango2
  SECTION:=luci
  CATEGORY:=LuCI
  SUBMENU:=3. Applications
  TITLE:=Start page, easy view and pages of TravelWrt
  DEPENDS:=+mango2-travel +luci-base +rpcd +rpcd-mod-ucode
  PKGARCH:=all
endef

define Package/luci-app-mango2/description
  Start page with tiles and Wi-Fi QR code, setup assistant, Wi-Fi uplink,
  VPN setup and switch, devices, guest Wi-Fi, more functions, diagnose,
  and the dashboard cards uplinks, VPN and finish setup.
endef

# on a running router (not in the ImageBuilder): LuCI and rpcd load the new pages, menus,
# ACLs and rpcd methods, as luci.mk does for LuCI's own packages
define Package/luci-app-mango2/postinst
[ -n "$${IPKG_INSTROOT}" ] || {
	rm -f /tmp/luci-indexcache.*
	rm -rf /tmp/luci-modulecache/
	killall -HUP rpcd 2>/dev/null
	exit 0
}
endef

define Build/Compile
endef

define Package/luci-app-mango2/install
	$(call Plus/InstallList,$(1))
endef

$(eval $(call BuildPackage,luci-app-mango2))
