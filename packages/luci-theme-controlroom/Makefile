include $(TOPDIR)/rules.mk

PKG_NAME:=luci-theme-controlroom
include ../plus.mk
include $(INCLUDE_DIR)/package.mk

define Package/luci-theme-controlroom
  SECTION:=luci
  CATEGORY:=LuCI
  SUBMENU:=4. Themes
  TITLE:=Control Room theme (dark, light, mono) with easy and advanced view
  DEPENDS:=+luci-base +luci-theme-bootstrap
  PKGARCH:=all
endef

define Package/luci-theme-controlroom/description
  A LuCI theme in four variants (follows the browser, dark, light, mono).
  With luci-app-travelwrt its menu starts in an easy view with the main pages;
  the full LuCI menu is one click away.
endef

# on a running router (not in the ImageBuilder): LuCI and rpcd load the new pages, menus,
# ACLs and rpcd methods, as luci.mk does for LuCI's own packages
define Package/luci-theme-controlroom/postinst
[ -n "$${IPKG_INSTROOT}" ] || {
	rm -f /tmp/luci-indexcache.*
	rm -rf /tmp/luci-modulecache/
	/etc/init.d/rpcd reload 2>/dev/null
	exit 0
}
endef

define Build/Compile
endef

define Package/luci-theme-controlroom/install
	$(call Plus/InstallList,$(1))
endef

$(eval $(call BuildPackage,luci-theme-controlroom))
