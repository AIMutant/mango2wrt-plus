# 9. TX power

> **Where:** `/etc/modules.d/mt7615e`, then **Network ➔ Wireless ➔ Edit ➔ Advanced Settings ➔ Maximum transmit power** · **Default:** off, the calibrated power (17 dBm on 2.4 GHz, 18 dBm on 5 GHz) · **Undo:** remove `max_txpower=25` from that file and reboot

Stock mt76 caps every channel at the target power in the factory calibration data, so asking for more with the `txpower` option does nothing. GL's firmware reaches 25 dBm by replacing that limit with a fixed 25, which also ignores the regulatory limit.

openwrt-mango2 patches mt76 with an opt-in module parameter, `max_txpower`. It is `0` by default: the calibrated limits stay, and the router stays cool and within the power budget of the USB port. Check your country's rules first: the regulatory limit still applies, and exceeding it is your responsibility.

## Switch it on

1. Load `mt7615-common` with the parameter before `mt7615e`, keep the file over upgrades, and reboot:

   ```sh
   # printf 'mt7615-common max_txpower=25\nmt7615e\n' > /etc/modules.d/mt7615e
   # grep -qxF /etc/modules.d/mt7615e /etc/sysupgrade.conf || echo /etc/modules.d/mt7615e >> /etc/sysupgrade.conf
   # reboot
   ```

2. Check: `cat /sys/module/mt7615_common/parameters/max_txpower` prints `25`.
3. Choose a level, with a country code set: in LuCI under **Network ➔ Wireless ➔ Edit ➔ Advanced Settings ➔ Maximum transmit power**, or with uci (the radio restarts, devices reconnect):

   ```sh
   # uci set wireless.radio_5g.txpower='20'
   # uci commit wireless
   # wifi reload
   ```

The per-rate offsets of the calibration data still apply on top. The ceiling follows the country code: with `CA`, for example, channels 36 to 48 stay lower than 149 to 165.

## Try a level live

To try a level without saving it, for example while walking around with iperf3 running, set it on the radio (the `phy`); mt7615 ignores `iw dev … set txpower` on an interface. Devices stay connected:

```sh
# iw phy phy1 set txpower fixed 2200   # 22 dBm on 5 GHz, in mBm
# iwinfo 5g-ap0 info | grep Tx-Power   # phy1-ap0 on a router set up before #193
```

Tested on hardware: 20, 18 and 25 dBm, applied live on 5 GHz.
