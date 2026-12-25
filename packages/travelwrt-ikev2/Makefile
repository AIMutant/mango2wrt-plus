include $(TOPDIR)/rules.mk

PKG_NAME:=travelwrt-ikev2
include ../plus.mk
include $(INCLUDE_DIR)/package.mk

define Package/travelwrt-ikev2
  SECTION:=net
  CATEGORY:=Network
  TITLE:=IKEv2 client (strongSwan) as a tunnel of TravelWrt
  DEPENDS:=+travelwrt +luci-app-travelwrt +strongswan-swanctl +strongswan-charon +strongswan-mod-kernel-netlink +strongswan-mod-socket-default +strongswan-mod-openssl +strongswan-mod-random +strongswan-mod-pem +strongswan-mod-pkcs1 +strongswan-mod-pubkey +strongswan-mod-x509 +strongswan-mod-eap-mschapv2 +strongswan-mod-eap-identity +strongswan-mod-md4 +strongswan-mod-vici +strongswan-mod-resolve +strongswan-mod-constraints +xfrm +ip-full +resolveip
  EXTRA_DEPENDS:=travelwrt (>=$(PKG_VERSION))
  PKGARCH:=all
endef

define Package/travelwrt-ikev2/description
  IKEv2 under TravelWrt > Tunnels: the slide switch, the kill switch and the DNS handling work
  with it as with WireGuard.
endef

# netifd learns new protocols only when it starts
define Package/travelwrt-ikev2/postinst
[ -n "$${IPKG_INSTROOT}" ] || {
	rm -f /tmp/luci-indexcache.*
	rm -rf /tmp/luci-modulecache/
	/etc/init.d/swanctl stop 2>/dev/null
	/etc/init.d/swanctl disable 2>/dev/null
	/etc/init.d/network restart
	/etc/init.d/rpcd reload 2>/dev/null
	exit 0
}
endef

# the interface goes with the package
define Package/travelwrt-ikev2/prerm
#!/bin/sh
[ -n "$${IPKG_INSTROOT}" ] || [ "$$PKG_UPGRADE" = 1 ] || /usr/sbin/travelwrt-tunnel purge ikev2 >/dev/null 2>&1
exit 0
endef

define Build/Compile
endef

define Package/travelwrt-ikev2/install
	$(call Plus/InstallList,$(1))
endef

$(eval $(call BuildPackage,travelwrt-ikev2))
