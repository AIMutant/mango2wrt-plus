include $(TOPDIR)/rules.mk

PKG_NAME:=mango2-travel
include ../plus.mk
include $(INCLUDE_DIR)/package.mk

define Package/mango2-travel
  SECTION:=utils
  CATEGORY:=Utilities
  TITLE:=Travel router functions of mango2wrt-plus (any router with OpenWrt 25.12)
  DEPENDS:=+travelmate +mwan3 +wireguard-tools +iptables-nft +nlbwmon
  PKGARCH:=all
endef

define Package/mango2-travel/description
  Slide switch with WireGuard, kill switch, hotel login, VPN DNS, VPN
  exceptions, Wi-Fi uplink with Travelmate, failover with mwan3, guest
  Wi-Fi, devices, schedule, WireGuard server, diagnose, GL.iNet settings
  import, and the defaults of a travel router (LAN 192.168.8.1, radio
  names, uplink metrics). The commands are mg1300-*. VPN exceptions by
  domain need dnsmasq-full instead of dnsmasq.
endef

define Package/mango2-travel/conffiles
/etc/config/mg1300
/etc/sysctl.d/21-mg1300-nlbwmon.conf
endef

define Build/Compile
endef

define Package/mango2-travel/install
	$(call Plus/InstallList,$(1))
endef

$(eval $(call BuildPackage,mango2-travel))
