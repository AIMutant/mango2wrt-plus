include $(TOPDIR)/rules.mk

PKG_NAME:=mango2-plus
include ../plus.mk
include $(INCLUDE_DIR)/package.mk

# Renamed to travelwrt-mango2 in v25.12.7-mg1300.3: this empty package depends on the new one, so that
# "apk upgrade" moves a router that has the old name over to it. Drop it with the next series.
define Package/mango2-plus
  SECTION:=utils
  CATEGORY:=Utilities
  TITLE:=Transition package: now travelwrt-mango2
  DEPENDS:=+travelwrt-mango2
  PKGARCH:=all
endef

define Package/mango2-plus/description
  mango2-plus is now called travelwrt-mango2. This empty package pulls in travelwrt-mango2, so
  apk upgrade moves routers over; it can be removed afterwards.
endef

define Build/Compile
endef

define Package/mango2-plus/install
	$(call Plus/InstallList,$(1))
endef

$(eval $(call BuildPackage,mango2-plus))
