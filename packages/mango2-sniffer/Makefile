include $(TOPDIR)/rules.mk

PKG_NAME:=mango2-sniffer
include ../plus.mk
include $(INCLUDE_DIR)/package.mk

# Renamed to travelwrt-sniffer in v25.12.7-mg1300.3: this empty package depends on the new one, so that
# "apk upgrade" moves a router that has the old name over to it. Drop it with the next series.
define Package/mango2-sniffer
  SECTION:=utils
  CATEGORY:=Utilities
  TITLE:=Transition package: now travelwrt-sniffer
  DEPENDS:=+travelwrt-sniffer
  PKGARCH:=all
endef

define Package/mango2-sniffer/description
  mango2-sniffer is now called travelwrt-sniffer. This empty package pulls in travelwrt-sniffer, so
  apk upgrade moves routers over; it can be removed afterwards.
endef

define Build/Compile
endef

define Package/mango2-sniffer/install
	$(call Plus/InstallList,$(1))
endef

$(eval $(call BuildPackage,mango2-sniffer))
