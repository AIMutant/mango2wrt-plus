# 14. Capture

The router can record the traffic of the devices on its own Wi-Fi and, in monitor mode, the frames of a Wi-Fi channel. **Use it only on networks and devices you own or may test, with permission.** Recording other people's traffic is illegal in many countries.

Nothing here is verified on a Mango 2 yet; the commands are standard OpenWrt tools. Please report results in a [hardware test report](../../../issues/new?template=hardware_test.yml).

## 0. LuCI page

**TravelWrt ➔ Capture** starts and stops a capture without SSH: interface, storage (USB stick or RAM), file size and number (ring), time limit, tcpdump filter, a monitor interface for Wi-Fi frames, and a list of recordings to download or delete. A capture also stops when free memory gets low. Behind it is `travelwrt-sniffer` (`travelwrt-sniffer status|start|stop|list|delete|monitor-add|monitor-del`, JSON output), so the same works from the shell. The page is tested with stand-ins only, not on the router yet ([#27](../../../issues/27)). Everything below shows what happens underneath.

![Capture page](images/screens/capture.png)

Every point of the page: [20. Capture](20-screens.md#capture).

## 1. Install

`tcpdump` is already in the image. For the rest, with a working uplink:

```sh
# apk update
# apk add nmap iftop mtr bmon aircrack-ng tcpreplay conntrack-tools
```

USB stick for the recordings (the RAM is only 128 MB, `/tmp` is RAM). The drivers for USB storage (ext4, FAT, exFAT) are part of the image; others come with `apk add` from OpenWrt's kernel module feed ([packages](07-packages.md)):

```sh
# block detect | uci import fstab
# uci set fstab.@mount[0].enabled='1'; uci commit fstab
# /etc/init.d/fstab enable; reboot
```

Format the stick as ext4 on your computer first. It is then mounted below `/mnt/`; check with `mount | grep /mnt`. **TravelWrt ➔ Capture** offers only folders on a mounted drive (and the RAM folder `/tmp/sniffer`): an empty folder below `/mnt` without a drive is part of the router's own flash, and a capture there would fill it ([#137](../../../issues/137)). The full list of optional packages is [`configs/packages-sniffer.txt`](07-packages.md#optional-capture-and-analysis-set).

## Which Wi-Fi networks are around? (LuCI)

**TravelWrt ➔ Capture** has the section *Wi-Fi networks around you*. **Scan now** lists every network both radios hear, strongest first: name (hidden ones are marked), signal bar and dBm, channel with band and width, security (open and WEP are highlighted, WPA, WPA2, WPA3, enterprise, WPS) and the BSSID; the router's own networks are marked *this router*. Below are two charts, one per band, with the number of networks per channel (colour = strongest signal on it, `*` = the channel of this router), which shows where a free channel is. *Refresh every 15 seconds* keeps it live. The scan works while the router's access points keep running; both radios scan at the same time, each once (Travelmate's client and the access point on one radio share it; the client scans), and a second request waits for a running scan and takes its result ([#144](../../../issues/144)). On a shell the same data is `travelwrt-sniffer scan`.

Tick the networks you own or may test and press **Use for capture**: the radio and channel of the first network and a filter for the ticked BSSIDs are filled in (`wlan addr1/addr2/addr3`), and `mon0` is picked as the interface. One radio listens to one channel at a time; the page says so when the ticked networks sit on different channels. Create `mon0` below, then start the capture. Capture only networks and devices you own or may test.

## 2. Record the clients' traffic

Everything your devices send through the router passes `br-lan`:

```sh
# tcpdump -i br-lan -w /mnt/sda1/all.pcap
# tcpdump -i br-lan -n host 192.168.8.123 -w /mnt/sda1/phone.pcap
# tcpdump -i br-lan -n ether host aa:bb:cc:dd:ee:ff
# tcpdump -i br-lan -n port 53
# tcpdump -i br-lan -C 50 -W 10 -w /mnt/sda1/ring.pcap
```

The last line writes ten files of 50 MB in a ring. Stop with Ctrl-C. Live view on your computer instead of a file:

```sh
$ ssh root@192.168.8.1 tcpdump -i br-lan -U -w - | wireshark -k -i -
```

Traffic inside a WireGuard tunnel is encrypted; record on `wg0` to see it before encryption, and on the uplink (`wlan` or `usb0`) to see what leaves the router. Find the names with `ip -br link`.

## 3. Wi-Fi frames (monitor mode)

```sh
# iw dev                                  # find the phy of the band you want
# iw phy phy0 interface add mon0 type monitor
# ip link set mon0 up
# iw dev mon0 set channel 6
# airodump-ng mon0
# tcpdump -i mon0 -w /mnt/sda1/air.pcap
```

Notes: an extra monitor interface shares the radio with the access point, so it follows the channel of the AP and the channel switch only works while no AP runs on that radio. For a free channel use the other band, or stop the AP on it (`wifi down`). Whether the MT7615E driver allows this next to an AP is not verified. Remove with `iw dev mon0 del`.

## 4. Other tools

```sh
# iftop -i br-lan      # who uses how much, per connection
# bmon                 # per interface
# conntrack -L         # current connections
# nmap -sn 192.168.1.0/24
# tcpreplay -i br-lan file.pcap
```

For totals per device see the column *Down / up* on **TravelWrt ➔ Devices**; it comes from `nlbwmon`, which is in the image. Its own pages: `apk add luci-app-nlbwmon`.

## 5. What survives a firmware update

A sysupgrade keeps the files listed in `/lib/upgrade/keep.d/travelwrt` (including `/root/`, `/etc/hosts`, the `uci` configs), but **not installed packages**. Before an update write the package list into `/root/`, afterwards install it again:

```sh
# cat /etc/apk/world > /root/packages-extra.txt
```

After the update, with an uplink (names in `world` may carry a version constraint, `apk` accepts them):

```sh
# apk update && apk add $(cat /root/packages-extra.txt)
```

Not verified on hardware: that `apk add` with the old `world` list works on the new image. If it complains, install the names that you know by hand. Copy recordings off the router first (`scp`); a USB stick is not touched by an update. Settings you changed with `uci` (fstab, network, firewall) stay; files you created elsewhere than the kept paths do not. Put scripts and capture settings below `/root/`, or list further paths in `/etc/sysupgrade.conf`:

```sh
# echo /etc/my-capture.conf >> /etc/sysupgrade.conf
```

Check what a backup would contain: `sysupgrade -l`.
