include $(TOPDIR)/rules.mk

PKG_NAME:=mango2-plus
include ../plus.mk
include $(INCLUDE_DIR)/package.mk

# Renamed to travelwrt-mango2 in v25.12.7-mg1300.3: this empty package depends on the new one, so that
# "apk upgrade" moves a router that has the old name over to it. It also depends on the other old
# names it pulled in before: apk then upgrades them to their empty versions instead of removing
# them, and the remove script of the old version (it stops and disables the services, which now
# belong to the new package) does not run. Drop them all together with the next series.
define Package/mango2-plus
  SECTION:=utils
  CATEGORY:=Utilities
  TITLE:=Transition package: now travelwrt-mango2
  DEPENDS:=+travelwrt-mango2 +mango2-travel +luci-app-mango2 +mango2-sniffer +luci-app-mango2-sniffer
  PKGARCH:=all
endef

define Package/mango2-plus/description
  mango2-plus is now called travelwrt-mango2. This empty package pulls in travelwrt-mango2, so
  apk upgrade moves routers over. Do not remove it on its own: apk would remove travelwrt-mango2
  with it. First install the new name: apk add travelwrt-mango2 && apk del mango2-plus
endef

define Build/Compile
endef

define Package/mango2-plus/install
	$(call Plus/InstallList,$(1))
endef

$(eval $(call BuildPackage,mango2-plus))
