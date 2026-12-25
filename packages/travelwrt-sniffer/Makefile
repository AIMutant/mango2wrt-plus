include $(TOPDIR)/rules.mk

PKG_NAME:=travelwrt-sniffer
include ../plus.mk
include $(INCLUDE_DIR)/package.mk

define Package/travelwrt-sniffer
  SECTION:=net
  CATEGORY:=Network
  TITLE:=Capture helper of TravelWrt (tcpdump, monitor mode)
  DEPENDS:=+tcpdump +iw
  EXTRA_DEPENDS:=travelwrt (>=$(PKG_VERSION))
  PKGARCH:=all
endef

define Package/travelwrt-sniffer/description
  travelwrt-sniffer: records the traffic of your own network to RAM or USB, or
  a monitor interface. Only for networks and devices you own or may test.
endef

define Build/Compile
endef

define Package/travelwrt-sniffer/install
	$(call Plus/InstallList,$(1))
endef

$(eval $(call BuildPackage,travelwrt-sniffer))
