# 4. Test it

Right after the first flash, and after every update, run the checks below. Everything here only reads, except the LED test (blinks the LEDs) and the iperf3 run.

## 4.1 Self-test (one command)

```sh
# mg1300-selftest
```

It checks the board name, persistent storage, free flash and RAM, both radios, the LAN bridge, uplink and DNS, the clock, USB, LEDs, the switch input, the packages from `configs/packages.txt`, the `mg1300-switch` service, the upgrade keep list and the root password. Without an uplink yet use `mg1300-selftest --offline`.

| Output | Meaning |
|---|---|
| `ok` | fine |
| `WARN` | worth a look, but nothing is broken (no uplink yet, package missing, no root password) |
| `FAIL` | something that should work does not: wrong board, no `/overlay`, fewer than two radios |

The exit status is 1 if anything failed. Paste the output into the issue if you ask for help.

## 4.2 Hardware checks: switch, reset button, LEDs, GPIO 15

These are the open hardware tests ([#6](../../../issues/6), [#8](../../../issues/8)); your output decides the defaults for the slide switch.

```sh
# mg1300-hwtest gpio        # asks you to put the switch in both positions
# mg1300-hwtest events      # log of switch, reset and usb-control events, Ctrl-C ends
# mg1300-hwtest leds        # blinks every LED one second
```

What to look at:

- **Switch:** `mg1300-hwtest gpio` prints the debugfs line for the switch in each position. Note which position shows `hi` and which `lo`, and which one you want to be "on" (WireGuard on). Set `boot_level` and `invert` in `/etc/config/mg1300` accordingly, see [tweaks](06-tweaks.md#slide-switch-and-wireguard).
- **Reset button:** a short press must not reboot unexpectedly in normal use; a long press at boot is OpenWrt's failsafe (see [flash](03-flash.md#openwrts-own-failsafe-mode)). `events` shows whether presses arrive.
- **GPIO 15 (`usb-control`):** run `mg1300-hwtest gpio` with nothing plugged in, with a phone, and with a power-hungry device. The level and `logread -e mg1300-usb` lines tell what it reacts to.
- **LEDs:** `white:system` is used for the tunnel state, `blue:run` for boot and running.

## 4.3 Wi-Fi

```sh
# iwinfo                     # both radios, channels, Tx-Power
# iw dev | grep -E 'Interface|ssid|channel'
```

Throughput against GL's firmware ([#9](../../../issues/9)): on the router run `iperf3 -s`, on a computer in the same Wi-Fi run `iperf3 -c 192.168.1.1 -t 30` and again with `-R` (router sends), at the same spot and on the same band. Do the same on GL's firmware before flashing if you can, and post both numbers. Distance, band and channel width change the result a lot, so write them down.

## 4.4 Uplinks

- **Wired WAN:** plug the internet cable into the WAN port; `ping -c3 1.1.1.1` and `nslookup openwrt.org` on the router.
- **Phone tethering (Android):** USB tethering on, cable into the router's USB port, then `ip -br addr show usb0` shows an address. iPhone: see [tweaks](06-tweaks.md#usb-tethering).
- **Wi-Fi uplink:** Travelmate, see [tweaks](06-tweaks.md#travelmate-hotel-and-airport-wi-fi).

## 4.5 Slide switch and WireGuard

With a WireGuard interface called `wg0` configured (see [tweaks](06-tweaks.md#slide-switch-and-wireguard)):

```sh
# mg1300-switch status
# logread -e mg1300-switch | tail -20
```

Test: switch on with an uplink (tunnel comes up), switch off (tunnel goes down at once), reboot with the switch on (tunnel starts only after the uplink works, the log says "waiting for an uplink"), reboot with the switch off (stays down). On a captive-portal Wi-Fi the tunnel must wait until you have logged in.

## 4.6 Upgrade keeps your files

Before you flash an update, check what would be kept:

```sh
# sysupgrade -l | grep -E '^/root|wireguard|travelmate|config/network'
```

After the update, `mg1300-selftest` must still work, and files in `/root` and the WireGuard settings must still be there.

## Report

Post the results in the issues: [#6](../../../issues/6) (switch, buttons, LEDs), [#8](../../../issues/8) (GPIO 15), [#9](../../../issues/9) (Wi-Fi), [#7](../../../issues/7) (switch and WireGuard). Black out serial numbers and real MAC addresses if the repository is public.
