# Slide switch and WireGuard

The slide switch controls a tunnel, by default the interface `wg0`. Configuration is in `/etc/config/mg1300`:

| Option | Meaning |
|---|---|
| `action` | `wireguard` or `none` |
| `interface` | netifd interface that the switch controls |
| `invert` | `1` swaps the two positions (default: GPIO low = "on", as on GL.iNet's firmware) |
| `probe_host`, `settle` | host that has to answer a ping through the uplink, and seconds to wait afterwards |
| `disable_auto` | sets `auto=0` on the interface so netifd does not start it before the uplink exists |
| *(metric)* | not an option: the daemon sets `metric=1` on the tunnel interface if it has none, and the image sets `metric=10` on `wan`. A tunnel that routes `0.0.0.0/0` with the same metric as the WAN would replace the WAN's default route, and the router would have no internet after you switch the tunnel off (found on the device). Keep the tunnel's metric lower than the WAN's |
| `wait_ntp`, `ntp_timeout` | wait for the clock to be set by NTP before starting the tunnel (default `1`), and start anyway after this many seconds of working uplink without a sync (default `120`, for networks that block NTP) |
| `boot_level` | level that `/sys/kernel/debug/gpio` shows in the "on" position (`hi`, `lo`, `auto` = `lo`) |

The tunnel is started only when the router has a working uplink: a default route that does not go through the tunnel and a successful ping to `probe_host`. A hotel network with a captive portal therefore counts as "no uplink" until you are logged in, for example through Travelmate. It also waits until NTP has set the clock: after a power cut the router starts with the last saved time, and a WireGuard peer drops every handshake whose timestamp is older than the last one it accepted. Found on the device: without the wait the tunnel came up, received nothing, and with the default route already in the tunnel NTP could not correct the clock; LAN clients had no internet until the clock was set. `mg1300-switch status` shows the clock state. Moving the switch to "off" stops the tunnel immediately. At boot the position is read from debugfs; if that is not possible, the daemon waits for the first switch event. The white LED shows the tunnel (`netdev` trigger on the interface, created once in `50-mg1300-switch`). The switch is the master. While it is on, the daemon starts the tunnel and brings it back if something takes it down, Travelmate included. With the switch off, the tunnel stops, unless Travelmate is set up to manage this interface (Travelmate's VPN handling is on and `trm_stdvpniface` or an uplink's `vpniface` is the same interface); then Travelmate's settings apply and the switch leaves the tunnel alone. Set `travelmate_when_off '0'` in `/etc/config/mg1300` if off should always stop the tunnel. `mg1300-switch status` shows which case applies. The option names are taken from Travelmate's source; the interplay is tested with stand-ins only, not on hardware (#7).

`mg1300-switch status` prints position, wanted state, tunnel and uplink. GPIO 15 (`usb-control` on GL's firmware) is described in the device tree and logged with `logread -e mg1300-usb`. On GL's firmware it is a "something is plugged in" signal, see [hardware and layout](11-hardware-and-layout.md#usb-port-power-and-gpio-15).

**What was measured on GL's firmware** (the vanilla image is not tested yet, [#6](../../../issues/6), [#7](../../../issues/7)):

- The switch is GPIO 16, active low. **On = pin low (`lo` in debugfs), off = `hi`.** That is why `boot_level auto` means `lo` and `invert` is `0`: moving to "on" gives `pressed`, to "off" `released`.
- GL's firmware sends **no event at boot**, in neither position. The state after boot comes from its saved configuration, not from the switch, so the two can disagree after the switch was moved while the router was off. This daemon reads the position from debugfs at boot for that reason.
- On GL's firmware, flipping the switch restarts the network for a few seconds (the LAN link drops briefly); expect the same when the tunnel starts or stops.

Whether debugfs shows the switch on the vanilla kernel still has to be checked with `mg1300-hwtest gpio`. The logic is covered by `tests/switch.sh`, which uses stand-ins for `uci`, `ifup` and `ping`.
