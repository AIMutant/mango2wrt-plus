# 15. USB LTE/4G modem

A USB LTE modem works as an uplink, like phone tethering ([packages](07-packages.md#usb-tethering)). Status: **not tested on this router yet** ([#33](../../../issues/33)); the packages and the build are prepared, the steps below are what should work and need a report from a real modem.

## What you need

1. **Drivers for the modem** from the release: `kmods-<tag>.tar.gz` holds `kmod-usb-net-qmi-wwan`, `kmod-usb-net-cdc-mbim`, `kmod-usb-wdm`, the USB serial drivers and a `README.txt` ([list](../configs/modules.txt)). The modules of the official feed do **not** fit this image (its kernel is built here), so `apk add kmod-...` from the internet fails.
2. **ModemManager** from the official feed: plain packages without a kernel dependency.

```sh
$ tar xzf kmods-<tag>.tar.gz && scp -O -r kmods-<tag> root@192.168.8.1:/tmp/
# apk update && apk add modemmanager luci-proto-modemmanager usbutils
# apk add --allow-untrusted /tmp/kmods-<tag>/kmod-usb-wdm-*.apk /tmp/kmods-<tag>/kmod-usb-net-qmi-wwan-*.apk
# reboot          # or plug the modem in again; ModemManager starts with the system
# lsusb -t        # shows which driver took the modem
```

Use `kmod-usb-net-cdc-mbim` instead of `qmi-wwan` for a modem in MBIM mode, and `kmod-usb-serial-option` (with `kmod-usb-serial` and `kmod-usb-serial-wwan`) for AT ports. Check the downloaded archive against the release's signed `sha256sums` first ([download](02-download.md)).

## In LuCI

**Network ➔ Interfaces ➔ Add new interface**, protocol **ModemManager**, pick the modem, enter the APN (and user/password if your provider needs them), IP type. Put the interface into the `wan` firewall zone. Give it a higher metric than the wired WAN (for example 30; the wired WAN has 10, USB tethering 20) so that the cable wins when both are up.

## Things to know

- **Dual stack:** if IPv6 fails with `ip-version-mismatch`, set the initial EPS bearer to `default` in the interface settings (reported for another MG1300 build, not verified here).
- **WireGuard over cellular:** use MTU 1280 on the tunnel to avoid black holes.
- **Slide switch and Travelmate:** the switch only controls the tunnel; the modem is an uplink like any other, see [slide switch](08-slide-switch.md).
- **Power:** a modem can draw more than a phone. The USB port is powered all the time ([hardware](11-hardware-and-layout.md#usb-port-power-and-gpio-15)); test with your modem before you rely on it.

Please report what you tried (modem model, QMI or MBIM, what `lsusb -t` and `mmcli -L` show) in [#33](../../../issues/33).
