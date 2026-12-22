include $(TOPDIR)/rules.mk

PKG_NAME:=mango2-travel
include ../plus.mk
include $(INCLUDE_DIR)/package.mk

# Renamed to travelwrt in v25.12.7-mg1300.3: this empty package depends on the new one, so that
# "apk upgrade" moves a router that has the old name over to it. Drop it with the next series.
define Package/mango2-travel
  SECTION:=utils
  CATEGORY:=Utilities
  TITLE:=Transition package: now travelwrt
  DEPENDS:=+travelwrt
  PKGARCH:=all
endef

define Package/mango2-travel/description
  mango2-travel is now called travelwrt. This empty package pulls in travelwrt, so
  apk upgrade moves routers over; it can be removed afterwards.
endef

define Build/Compile
endef

define Package/mango2-travel/install
	$(call Plus/InstallList,$(1))
endef

$(eval $(call BuildPackage,mango2-travel))
