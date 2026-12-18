include $(TOPDIR)/rules.mk

PKG_NAME:=mango2-sniffer
include ../plus.mk
include $(INCLUDE_DIR)/package.mk

define Package/mango2-sniffer
  SECTION:=net
  CATEGORY:=Network
  TITLE:=Capture helper of mango2wrt-plus (tcpdump, monitor mode)
  DEPENDS:=+tcpdump +iw
  PKGARCH:=all
endef

define Package/mango2-sniffer/description
  mg1300-sniffer: records the traffic of your own network to RAM or USB, or
  a monitor interface. Only for networks and devices you own or may test.
endef

define Build/Compile
endef

define Package/mango2-sniffer/install
	$(call Plus/InstallList,$(1))
endef

$(eval $(call BuildPackage,mango2-sniffer))
