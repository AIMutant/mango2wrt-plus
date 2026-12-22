include $(TOPDIR)/rules.mk

PKG_NAME:=luci-app-mango2
include ../plus.mk
include $(INCLUDE_DIR)/package.mk

# Renamed to luci-app-travelwrt in v25.12.7-mg1300.3: this empty package depends on the new one, so that
# "apk upgrade" moves a router that has the old name over to it. Drop it with the next series.
define Package/luci-app-mango2
  SECTION:=utils
  CATEGORY:=Utilities
  TITLE:=Transition package: now luci-app-travelwrt
  DEPENDS:=+luci-app-travelwrt
  PKGARCH:=all
endef

define Package/luci-app-mango2/description
  luci-app-mango2 is now called luci-app-travelwrt. This empty package pulls in luci-app-travelwrt, so
  apk upgrade moves routers over; it can be removed afterwards.
endef

define Build/Compile
endef

define Package/luci-app-mango2/install
	$(call Plus/InstallList,$(1))
endef

$(eval $(call BuildPackage,luci-app-mango2))
