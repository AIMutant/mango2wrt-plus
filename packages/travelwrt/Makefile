include $(TOPDIR)/rules.mk

PKG_NAME:=travelwrt
include ../plus.mk
include $(INCLUDE_DIR)/package.mk

define Package/travelwrt
  SECTION:=utils
  CATEGORY:=Utilities
  TITLE:=Travel router functions of TravelWrt (any router with OpenWrt 25.12)
  DEPENDS:=+travelmate +mwan3 +wireguard-tools +iptables-nft +nlbwmon
  PKGARCH:=all
endef

define Package/travelwrt/description
  Slide switch with WireGuard, kill switch, hotel login, VPN DNS, VPN
  exceptions, Wi-Fi uplink with Travelmate, failover with mwan3, guest
  Wi-Fi, devices, schedule, WireGuard server, diagnose, GL.iNet settings
  import, and the defaults of a travel router (LAN 192.168.8.1, radio
  names, uplink metrics). The commands are travelwrt-*. VPN exceptions by
  domain need dnsmasq-full instead of dnsmasq.
endef

define Package/travelwrt/conffiles
/etc/config/travelwrt
/etc/sysctl.d/21-travelwrt-nlbwmon.conf
endef

# The move from mango2-travel (up to v25.12.7-mg1300.2) is a fresh install for apk, and OpenWrt's
# package script then switches every service on. Services that were switched off by hand stay off:
# noted before, switched off again after. travelwrt-apply, -usb and -usbmuxd are not in the list, their
# uci-defaults switch them on at every upgrade on purpose.
define Package/travelwrt/preinst
#!/bin/sh
[ -z "$${IPKG_INSTROOT}" ] || exit 0
rm -f /tmp/travelwrt.services-off
[ -f /lib/apk/packages/mango2-travel.list ] || exit 0
# the services had the names mg1300-* then (#303)
for s in switch dns schedule; do
	[ -x "/etc/init.d/mg1300-$$s" ] || continue
	"/etc/init.d/mg1300-$$s" enabled || echo "travelwrt-$$s" >> /tmp/travelwrt.services-off
done
exit 0
endef

define Package/travelwrt/postinst
#!/bin/sh
[ -z "$${IPKG_INSTROOT}" ] || exit 0
[ -f /tmp/travelwrt.services-off ] || exit 0
while read -r s; do
	"/etc/init.d/$$s" stop
	"/etc/init.d/$$s" disable
done < /tmp/travelwrt.services-off
rm -f /tmp/travelwrt.services-off
exit 0
endef

define Build/Compile
endef

define Package/travelwrt/install
	$(call Plus/InstallList,$(1))
endef

$(eval $(call BuildPackage,travelwrt))
