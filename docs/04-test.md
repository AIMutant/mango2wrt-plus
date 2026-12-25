# 4. Test it

Right after the first flash, and after every update, run the checks below. Everything here only reads, except the LED test (blinks the LEDs) and the iperf3 run.

## 4.1 Self-test (one command)

```sh
# mg1300-selftest
```

It checks the board name, persistent storage, free flash and RAM, both radios, the LAN bridge, uplink and DNS, the clock, USB, LEDs, the switch input, the packages from `configs/packages.txt`, the `travelwrt-switch` service, the upgrade keep list and the root password. Without an uplink yet use `mg1300-selftest --offline`.

| Output | Meaning |
|---|---|
| `ok` | fine |
| `WARN` | worth a look, but nothing is broken (no uplink yet, package missing, no root password) |
| `FAIL` | something that should work does not: wrong board, no `/overlay`, fewer than two radios |

The exit status is 1 if anything failed. Paste the output into the issue if you ask for help.

**After a kernel crash** (images from openwrt-mango2 v25.12.7-mango2.2 on): the router restarts by itself and keeps the kernel's last messages in `/sys/fs/pstore`, and the self-test says whether there is such a log. It lives in RAM, so pulling the power loses it. Where to read it and what to remove before posting it: [crash log](https://github.com/AIMutant/openwrt-mango2/blob/main/mango2/README.md#crash-log).

## 4.2 Hardware checks: switch, reset button, LEDs, GPIO 15

These tests were run on GL's firmware first and confirmed on this image ([#6](../../../issues/6), [#8](../../../issues/8)). The **reference values** are listed after the commands; compare your output with them.

```sh
# mg1300-hwtest gpio        # asks you to put the switch in both positions
# mg1300-hwtest events      # log of switch, reset and usb-control events, Ctrl-C ends
# mg1300-hwtest leds        # blinks every LED one second
```

What to look at:

- **Switch:** `mg1300-hwtest gpio` prints the debugfs line for the switch in each position. Note which position shows `hi` and which `lo`, and which one you want to be "on" (WireGuard on). Set `boot_level` and `invert` in `/etc/config/travelwrt` accordingly, see [8. Slide switch](08-slide-switch.md).
- **Reset button:** a short press must not reboot unexpectedly in normal use; a long press at boot is OpenWrt's failsafe (see [flash](03-flash.md#openwrts-own-failsafe-mode)). `events` shows whether presses arrive.
- **GPIO 15 (`usb-control`):** run `mg1300-hwtest gpio` with nothing plugged in, with a phone, and with a power-hungry device. The level and `logread -e travelwrt-usb` lines tell what it reacts to.
- **LEDs:** `white:system` is used for the tunnel state, `blue:run` for boot and running.

Reference values measured on GL's firmware 4.11.2 ([#6](../../../issues/6), [#8](../../../issues/8)):

| Item | GL's firmware |
|---|---|
| Switch, GPIO 16, active low | on = `lo`, off = `hi`; `pressed` when moved on, `released` when moved off |
| Event at boot | none, in either position |
| Reset, GPIO 18, active low | `hi` idle, `lo` while pressed; under 3 s does nothing (3 to 8 s: network reset, over 8 s: factory reset on GL's firmware) |
| `white:system` (GPIO 13), `blue:run` (GPIO 14) | both active low, both switchable through `/sys/class/leds/*/brightness`; blue blinks at 1 Hz after boot |
| GPIO 15, active low | `hi` with nothing plugged in, `lo` as soon as a device is connected, even a power-only cable; GL's driver sets GPIO 12 (USB power) to 0 a moment after unplugging and to 1 about 4 s after plugging in |

GL's firmware also runs a LED daemon (`gl_led`) that rewrites the LEDs every two seconds; on this image nothing does that, so manual LED writes stay.

## 4.3 Wi-Fi

```sh
# iwinfo                     # both radios, channels, Tx-Power
# iw dev | grep -E 'Interface|ssid|channel'
```

Throughput against GL's firmware ([#9](../../../issues/9), measured and closed): on the router run `iperf3 -s`, on a computer in the same Wi-Fi run `iperf3 -c 192.168.8.1 -t 30` and again with `-R` (router sends), at the same spot and on the same band. For a fair test of a wired path put the server on a wired host behind the router, not on the router, and force 40 MHz on 2.4 GHz (`option noscan '1'` on the radio): with neighbouring networks OpenWrt drops to 20 MHz by itself. Measured with the same laptop at the same spot (1 m, 30 s runs, 3 runs per direction plus `-P 4`):

| Band | GL stock 4.11.2 | This image (rc1) |
|---|---|---|
| 2.4 GHz, channel 6, HT40 | 190 to 200 Mbit/s each way | 194 to 201 Mbit/s each way, link rate 300 Mbit/s |
| 5 GHz, channel 36, VHT80, single runs | 207 to 408 Mbit/s | 374 to 675 Mbit/s |
| 5 GHz, `-P 4` down / up | 514 / 348 Mbit/s | 673 / 677 Mbit/s, link rate 867 Mbit/s |

No regression on either band; 5 GHz is clearly faster. TX power was the OpenWrt default (17 and 18 dBm). The 5 GHz single runs vary a lot, so repeat them and use `-P 4`. Post your own numbers in a [hardware test report](../../../issues/new?template=hardware_test.yml); distance, band and channel width change the result a lot, so write them down.

## 4.4 Uplinks

- **Wired WAN:** plug the internet cable into the WAN port; `ping -c3 1.1.1.1` and `nslookup openwrt.org` on the router.
- **Phone tethering (Android):** USB tethering on, cable into the router's USB port, then `ip -br addr show usb0` shows an address. iPhone: see [19. USB tethering](19-internet.md#usb-tethering).
- **Wi-Fi uplink:** Travelmate, see [19. Travelmate](19-internet.md#travelmate-hotel-and-airport-wi-fi).
- **USB port power:** with a USB stick plugged in, `mg1300-usb-power cycle 3`: the stick disappears from `lsusb` and `dmesg` shows it again after a few seconds; `mg1300-usb-power status` says `on` afterwards.

## 4.5 Slide switch and WireGuard

With a WireGuard interface called `wg0` configured (see [8. VPN setup](08-slide-switch.md#vpn-setup)):

```sh
# travelwrt-switch status
# logread -e travelwrt-switch | tail -20
```

Test: switch on with an uplink (tunnel comes up), switch off (tunnel goes down at once), reboot with the switch on (tunnel starts only after the uplink works, the log says "waiting for an uplink"), reboot with the switch off (stays down). On a captive-portal Wi-Fi the tunnel must wait until you have logged in.

## 4.6 Upgrade keeps your files

Before you flash an update, check what would be kept:

```sh
# sysupgrade -l | grep -E '^/root|wireguard|travelmate|config/network'
```

After the update, `mg1300-selftest` must still work, and files in `/root` and the WireGuard settings must still be there.

## 4.7 Packages and feeds

```sh
# apk list -I 'travelwrt*' 'luci-app-travelwrt*' luci-theme-controlroom 'mango2*'   # this image's packages and versions
# cat /etc/apk/repositories.d/*.list                                 # the feeds
# apk update && apk upgrade -s                                       # what an upgrade would change
```

Expected: the packages with the version of the release (for example `25.12.7.3`), the feeds of openwrt-mango2 and of TravelWrt, and `apk update` without errors while the uplink is up ([packages](07-packages.md#the-packages-of-this-image-and-apk-upgrade)).

## 4.8 Load, memory and temperature

What the router does under load, measured once on a Mango 2 with the TravelWrt image (openwrt-mango2 v25.12.7-mango2.1, TravelWrt 25.12.7.3). The setup was the one of a hotel room: the router connected to an existing 2.4 GHz network (HT20, signal -45 dBm, link rate 144 Mbit/s) and offering its own networks on both bands.

| Situation | CPU, all threads | Busiest thread | Available RAM | Radio chip | Speed |
|---|---|---|---|---|---|
| Idle | 3 % | not measured | 52 to 54 MB | 48 °C | |
| Download from the internet | 40 to 44 % | 69 to 73 % | 52 to 53 MB | 48 to 52 °C | 86 to 93 Mbit/s |
| The same through WireGuard | 77 % | 88 % | 52 MB | 52 °C | 90 Mbit/s |
| Wi-Fi uplink alone, sending | 18 % | not measured | 53 MB | 48 to 52 °C | 106 Mbit/s |
| Wi-Fi uplink alone, receiving | 34 % | not measured | 53 MB | 48 to 52 °C | 100 Mbit/s |
| All four threads busy for 5 minutes | 99 % | not measured | 53 MB | at most 52 °C | |

RAM is `MemAvailable` out of 116 MB. Ping to `1.1.1.1` while this ran, average and highest value:

| Situation | Average | Highest |
|---|---|---|
| Idle | 13 to 16 ms | 27 ms |
| Download | 20 to 28 ms | 44 ms |
| Download through WireGuard | 38 ms | 94 ms |
| All threads busy | 15 ms | 30 ms |

No packet was lost in the runs that counted losses (the downloads), and the kernel log showed no out-of-memory or crash messages.

How to read this:

- **The Wi-Fi uplink was the limit,** not the processor, with and without the VPN. A hotel network is usually slower than this.
- **The VPN costs processor time,** not speed at this rate: the CPU load almost doubles. A much faster uplink would reach the limit of the processor with the VPN first.
- **The VPN server was close:** it sat behind the same internet connection as the Wi-Fi uplink. Over a distant server the speed is bounded by that server's upload and the way to it.
- **Uplink on 2.4 GHz:** connect your own devices to the router's 5 GHz network, so that the two paths do not share one radio.

Not measured: traffic of devices behind the router (none was connected, the router downloaded by itself), several devices at once, the temperature of the processor or the case (the board has no sensor for the processor), the room temperature, and runs over hours.

To repeat it:

```sh
# cat /sys/class/hwmon/hwmon0/temp1_input    # radio chip, in thousandths of a degree
# cat /proc/loadavg; grep MemAvailable /proc/meminfo
# iperf3 -c SERVER -t 45                     # SERVER: a computer in the uplink network; -R for receiving
# curl -o /dev/null -w '%{speed_download}\n' http://SERVER/FILE    # a large file, in bytes per second
# travelwrt-switch override on                  # VPN on without the slide switch
# travelwrt-switch override clear               # back to the position of the switch
```

Downloads with `https` that the router runs itself are slower (12 to 79 Mbit/s here, depending on the server), because one thread decrypts them. Devices behind the router decrypt their own traffic.

## Report

Post results that differ from the reference values in a [hardware test report](../../../issues/new?template=hardware_test.yml), and field results in [#80](../../../issues/80). Remove serial numbers, real MAC addresses and network names first: the repository is public.
