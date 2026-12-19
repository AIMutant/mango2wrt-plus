include $(TOPDIR)/rules.mk

PKG_NAME:=luci-app-mango2-sniffer
include ../plus.mk
include $(INCLUDE_DIR)/package.mk

define Package/luci-app-mango2-sniffer
  SECTION:=luci
  CATEGORY:=LuCI
  SUBMENU:=3. Applications
  TITLE:=Capture page for mango2-sniffer
  DEPENDS:=+mango2-sniffer +luci-base +rpcd
  PKGARCH:=all
endef

define Package/luci-app-mango2-sniffer/description
  The page mango2wrt > Capture: start and stop a capture, download it.
endef

# on a running router (not in the ImageBuilder): LuCI and rpcd load the new pages, menus,
# ACLs and rpcd methods, as luci.mk does for LuCI's own packages
define Package/luci-app-mango2-sniffer/postinst
[ -n "$${IPKG_INSTROOT}" ] || {
	rm -f /tmp/luci-indexcache.*
	rm -rf /tmp/luci-modulecache/
	killall -HUP rpcd 2>/dev/null
	exit 0
}
endef

define Build/Compile
endef

define Package/luci-app-mango2-sniffer/install
	$(call Plus/InstallList,$(1))
endef

$(eval $(call BuildPackage,luci-app-mango2-sniffer))
