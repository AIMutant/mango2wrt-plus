# TX power

Stock mt76 caps every channel at the target power in the factory calibration data, 17 dBm on 2.4 GHz and 18 dBm on 5 GHz on this board, so asking for more with the `txpower` option does nothing. GL's 25 dBm module on the stock firmware works by replacing that one instruction in `mt7615_init_txpower` with a hard 25, which also ignores the regulatory limit.

The mt76 patch in [openwrt-mango2](https://github.com/AIMutant/openwrt-mango2) adds an opt-in `max_txpower` module parameter (`0` by default, keeping the stock EEPROM limits so the router stays cool and within USB power budgets out of the box). Because OpenWrt only ships `/etc/modules.d/mt7615e`, prepend `mt7615-common max_txpower=25` above `mt7615e` so `kmodloader` loads `mt7615-common` with the parameter before `mt7615e` pulls it in, add the file to `/etc/sysupgrade.conf` so it survives OTA upgrades, and reboot:

```sh
printf 'mt7615-common max_txpower=25\nmt7615e\n' > /etc/modules.d/mt7615e
grep -qxF '/etc/modules.d/mt7615e' /etc/sysupgrade.conf || echo '/etc/modules.d/mt7615e' >> /etc/sysupgrade.conf
reboot
```

After rebooting, verify `/sys/module/mt7615_common/parameters/max_txpower` prints `25`. Regulatory limits still apply, and per-rate power offsets from the calibration data still apply on top.

Once unlocked (and a country code is set), the higher levels appear in LuCI under **Network ➔ Wireless ➔ Edit ➔ Advanced Settings ➔ Maximum transmit power**, or you can set a level via UCI and keep it across reboots (the radio restarts, clients reconnect):

```sh
uci set wireless.radio_5g.txpower='20'
uci commit wireless
wifi reload
```

To try a level live without saving it, for example while walking around with iperf3 running, set it on the radio (the `phy`), not the interface. mt7615 ignores the per-interface `iw dev ... set txpower`. Clients stay connected through the change:

```sh
iw phy phy1 set txpower fixed 2200   # 22 dBm on 5 GHz, in mBm
iwinfo 5g-ap0 info | grep Tx-Power   # phy1-ap0 on a router set up before #193
```

Tested on hardware: 20, 18 and 25 dBm all applied live on 5 GHz.

The ceiling follows the country code, so with `CA` channels 36 to 48 stay lower than 149 to 165.
