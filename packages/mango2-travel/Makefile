include $(TOPDIR)/rules.mk

PKG_NAME:=mango2-travel
include ../plus.mk
include $(INCLUDE_DIR)/package.mk

# Renamed to travelwrt in v25.12.7-mg1300.3: this empty package depends on the new one, so that
# "apk upgrade" moves a router that has the old name over to it. It also depends on the other old
# names it pulled in before: apk then upgrades them to their empty versions instead of removing
# them, and the remove script of the old version (it stops and disables the services, which now
# belong to the new package) does not run. Drop them all together with the next series.
define Package/mango2-travel
  SECTION:=utils
  CATEGORY:=Utilities
  TITLE:=Transition package: now travelwrt
  DEPENDS:=+travelwrt
  PKGARCH:=all
endef

define Package/mango2-travel/description
  mango2-travel is now called travelwrt. This empty package pulls in travelwrt, so
  apk upgrade moves routers over. Do not remove it on its own: apk would remove travelwrt
  with it. First install the new name: apk add travelwrt && apk del mango2-travel
endef

define Build/Compile
endef

define Package/mango2-travel/install
	$(call Plus/InstallList,$(1))
endef

$(eval $(call BuildPackage,mango2-travel))
