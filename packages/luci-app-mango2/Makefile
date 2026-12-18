include $(TOPDIR)/rules.mk

PKG_NAME:=luci-app-mango2
include ../plus.mk
include $(INCLUDE_DIR)/package.mk

define Package/luci-app-mango2
  SECTION:=luci
  CATEGORY:=LuCI
  SUBMENU:=3. Applications
  TITLE:=Start page, easy view and pages of mango2wrt-plus
  DEPENDS:=+mango2-travel +luci-base +rpcd
  PKGARCH:=all
endef

define Package/luci-app-mango2/description
  Start page with tiles and Wi-Fi QR code, setup assistant, Wi-Fi uplink,
  VPN setup and switch, devices, guest Wi-Fi, more functions, diagnose,
  and the dashboard cards uplinks, VPN and finish setup.
endef

define Build/Compile
endef

define Package/luci-app-mango2/install
	$(call Plus/InstallList,$(1))
endef

$(eval $(call BuildPackage,luci-app-mango2))
