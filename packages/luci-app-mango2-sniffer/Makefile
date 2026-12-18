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
  The page Services > Capture: start and stop a capture, download it.
endef

define Build/Compile
endef

define Package/luci-app-mango2-sniffer/install
	$(call Plus/InstallList,$(1))
endef

$(eval $(call BuildPackage,luci-app-mango2-sniffer))
