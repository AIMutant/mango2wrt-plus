include $(TOPDIR)/rules.mk

PKG_NAME:=luci-app-mango2-sniffer
include ../plus.mk
include $(INCLUDE_DIR)/package.mk

# Renamed to luci-app-travelwrt-sniffer in v25.12.7-mg1300.3: this empty package depends on the new one, so that
# "apk upgrade" moves a router that has the old name over to it. Drop it with the next series.
define Package/luci-app-mango2-sniffer
  SECTION:=utils
  CATEGORY:=Utilities
  TITLE:=Transition package: now luci-app-travelwrt-sniffer
  DEPENDS:=+luci-app-travelwrt-sniffer
  PKGARCH:=all
endef

define Package/luci-app-mango2-sniffer/description
  luci-app-mango2-sniffer is now called luci-app-travelwrt-sniffer. This empty package pulls in luci-app-travelwrt-sniffer, so
  apk upgrade moves routers over; it can be removed afterwards.
endef

define Build/Compile
endef

define Package/luci-app-mango2-sniffer/install
	$(call Plus/InstallList,$(1))
endef

$(eval $(call BuildPackage,luci-app-mango2-sniffer))
