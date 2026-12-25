include $(TOPDIR)/rules.mk

PKG_NAME:=travelwrt-mango2
include ../plus.mk
include $(INCLUDE_DIR)/package.mk

define Package/travelwrt-mango2
  SECTION:=utils
  CATEGORY:=Utilities
  TITLE:=TravelWrt for the GL-MG1300: everything, with the online upgrade of its images
  DEPENDS:=+mango2-tools +gl-upgrade +luci-app-gl-upgrade +travelwrt +luci-app-travelwrt +luci-theme-controlroom +luci-app-travelwrt-sniffer +luci-app-travelmate +luci-app-mwan3 +luci-proto-wireguard +luci-mod-dashboard +luci-theme-footstrap +https-dns-proxy +luci-app-https-dns-proxy +adblock-fast +luci-app-adblock-fast +zram-swap
  EXTRA_DEPENDS:=travelwrt (>=$(PKG_VERSION))
  PKGARCH:=all
  CONFLICTS:=mango2-release
endef

define Package/travelwrt-mango2/description
  For the GL-MG1300 (Mango 2) with openwrt-mango2: pulls in all packages of
  TravelWrt and points the online upgrade and apk to its releases and
  package feed (with their keys). Instead of mango2-release of openwrt-mango2.
  Other routers install the single packages (luci-app-travelwrt and so on).
endef

define Package/travelwrt-mango2/conffiles
/etc/gl-upgrade.conf
/etc/sysctl.d/20-travelwrt-memory.conf
endef

define Build/Compile
endef

define Package/travelwrt-mango2/install
	$(call Plus/InstallList,$(1))
	# release candidates take their packages from the feed of release candidates, never the other way
	$(if $(findstring _rc,$(PKG_VERSION)),sed -i 's|/packages.adb|-rc/packages.adb|' $(1)/etc/apk/repositories.d/mango2-plus.list)
endef

$(eval $(call BuildPackage,travelwrt-mango2))
