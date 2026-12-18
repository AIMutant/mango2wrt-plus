# 15. USB LTE/4G modem

A USB LTE modem works as an uplink, like phone tethering ([packages](07-packages.md#usb-tethering)). Status: **not tested on this router yet** ([#33](../../../issues/33)); the packages and the build are prepared, the steps below are what should work and need a report from a real modem.

## What you need

1. **Drivers for the modem**: `kmod-usb-net-qmi-wwan`, `kmod-usb-net-cdc-mbim`, `kmod-usb-wdm` and the USB serial drivers ([list](../configs/modules.txt)) come from OpenWrt's kernel module feed: the kernel of openwrt-mango2 is configured exactly as OpenWrt's, so its modules fit, and the router has that feed in `/etc/apk/repositories.d/distfeeds.list`. (Up to openwrt-mango2 `v25.12.6-mango2.1-rc2` and mango2wrt-plus rc17 the kernel was its own, and the modules came from the feed of openwrt-mango2.)
2. **ModemManager** from the official feed: plain packages without a kernel dependency.

```sh
# apk update && apk add modemmanager luci-proto-modemmanager usbutils kmod-usb-wdm kmod-usb-net-qmi-wwan
# reboot          # or plug the modem in again; ModemManager starts with the system
# lsusb -t        # shows which driver took the modem
```

Use `kmod-usb-net-cdc-mbim` instead of `qmi-wwan` for a modem in MBIM mode, and `kmod-usb-serial-option` (with `kmod-usb-serial` and `kmod-usb-serial-wwan`) for AT ports. Up to rc17 the modules were in `kmods-<tag>.tar.gz` of the release; that file is gone.

## In LuCI

**Network ➔ Interfaces ➔ Add new interface**, protocol **ModemManager**, pick the modem, enter the APN (and user/password if your provider needs them), IP type. Put the interface into the `wan` firewall zone. Give it a higher metric than the wired WAN (for example 30; the wired WAN has 10, USB tethering 20) so that the cable wins when both are up.

## Things to know

- **Dual stack:** if IPv6 fails with `ip-version-mismatch`, set the initial EPS bearer to `default` in the interface settings (reported for another MG1300 build, not verified here).
- **WireGuard over cellular:** use MTU 1280 on the tunnel to avoid black holes.
- **Slide switch and Travelmate:** the switch only controls the tunnel; the modem is an uplink like any other, see [slide switch](08-slide-switch.md).
- **Power:** a modem can draw more than a phone. The USB port is powered all the time ([hardware](11-hardware-and-layout.md#usb-port-power-and-gpio-15)); test with your modem before you rely on it.

Please report what you tried (modem model, QMI or MBIM, what `lsusb -t` and `mmcli -L` show) in [#33](../../../issues/33).
