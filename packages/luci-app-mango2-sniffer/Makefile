include $(TOPDIR)/rules.mk

PKG_NAME:=luci-app-mango2-sniffer
include ../plus.mk
include $(INCLUDE_DIR)/package.mk

# Renamed to luci-app-travelwrt-sniffer in v25.12.7-mg1300.3: this empty package depends on the new one, so that
# "apk upgrade" moves a router that has the old name over to it. It also depends on the other old
# names it pulled in before: apk then upgrades them to their empty versions instead of removing
# them, and the remove script of the old version (it stops and disables the services, which now
# belong to the new package) does not run. Drop them all together with the next series.
define Package/luci-app-mango2-sniffer
  SECTION:=utils
  CATEGORY:=Utilities
  TITLE:=Transition package: now luci-app-travelwrt-sniffer
  DEPENDS:=+luci-app-travelwrt-sniffer +mango2-sniffer
  PKGARCH:=all
endef

define Package/luci-app-mango2-sniffer/description
  luci-app-mango2-sniffer is now called luci-app-travelwrt-sniffer. This empty package pulls in luci-app-travelwrt-sniffer, so
  apk upgrade moves routers over. Do not remove it on its own: apk would remove luci-app-travelwrt-sniffer
  with it. First install the new name: apk add luci-app-travelwrt-sniffer && apk del luci-app-mango2-sniffer
endef

define Build/Compile
endef

define Package/luci-app-mango2-sniffer/install
	$(call Plus/InstallList,$(1))
endef

$(eval $(call BuildPackage,luci-app-mango2-sniffer))
