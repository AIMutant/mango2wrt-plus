include $(TOPDIR)/rules.mk

PKG_NAME:=mango2-plus
include ../plus.mk
include $(INCLUDE_DIR)/package.mk

define Package/mango2-plus
  SECTION:=utils
  CATEGORY:=Utilities
  TITLE:=mango2wrt-plus for the GL-MG1300: everything, with the online upgrade of its images
  DEPENDS:=+mango2-tools +gl-upgrade +luci-app-gl-upgrade +mango2-travel +luci-app-mango2 +luci-theme-controlroom +luci-app-mango2-sniffer +luci-app-travelmate +luci-app-mwan3 +luci-proto-wireguard +luci-mod-dashboard +luci-theme-footstrap +https-dns-proxy +luci-app-https-dns-proxy +adblock-fast +luci-app-adblock-fast +zram-swap
  PKGARCH:=all
  CONFLICTS:=mango2-release
endef

define Package/mango2-plus/description
  For the GL-MG1300 (Mango 2) with openwrt-mango2: pulls in all packages of
  mango2wrt-plus and points the online upgrade and apk to its releases and
  package feed (with their keys). Instead of mango2-release of openwrt-mango2.
  Other routers install the single packages (luci-app-mango2 and so on).
endef

define Package/mango2-plus/conffiles
/etc/gl-upgrade.conf
/etc/sysctl.d/20-mg1300-memory.conf
endef

define Build/Compile
endef

define Package/mango2-plus/install
	$(call Plus/InstallList,$(1))
	# release candidates take their packages from the feed of release candidates, never the other way
	$(if $(findstring _rc,$(PKG_VERSION)),sed -i 's|/packages.adb|-rc/packages.adb|' $(1)/etc/apk/repositories.d/mango2-plus.list)
endef

$(eval $(call BuildPackage,mango2-plus))
