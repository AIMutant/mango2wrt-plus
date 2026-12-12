# Slide switch and WireGuard

The slide switch controls a tunnel, by default the interface `wg0`. Configuration is in `/etc/config/mg1300`:

| Option | Meaning |
|---|---|
| `action` | `wireguard` or `none` |
| `interface` | netifd interface that the switch controls |
| `invert` | `1` swaps the two positions (default: GPIO low = "on", as on GL.iNet's firmware) |
| `probe_host`, `settle` | host that has to answer a ping through the uplink, and seconds to wait afterwards |
| `disable_auto` | sets `auto=0` on the interface so netifd does not start it before the uplink exists |
| `boot_level` | level that `/sys/kernel/debug/gpio` shows in the "on" position (`hi`, `lo`, `auto` = `hi`) |

The tunnel is started only when the router has a working uplink: a default route that does not go through the tunnel and a successful ping to `probe_host`. A hotel network with a captive portal therefore counts as "no uplink" until you are logged in, for example through Travelmate. Moving the switch to "off" stops the tunnel immediately. At boot the position is read from debugfs; if that is not possible, the daemon waits for the first switch event. The white LED shows the tunnel (`netdev` trigger on the interface, created once in `50-mg1300-switch`). The switch is the master. While it is on, the daemon starts the tunnel and brings it back if something takes it down, Travelmate included. With the switch off, the tunnel stops, unless Travelmate is set up to manage this interface (Travelmate's VPN handling is on and `trm_stdvpniface` or an uplink's `vpniface` is the same interface); then Travelmate's settings apply and the switch leaves the tunnel alone. Set `travelmate_when_off '0'` in `/etc/config/mg1300` if off should always stop the tunnel. `mg1300-switch status` shows which case applies. The option names are taken from Travelmate's source; the interplay is tested with stand-ins only, not on hardware (#7).

`mg1300-switch status` prints position, wanted state, tunnel and uplink. GPIO 15 (`usb-control` on GL's firmware) is described in the device tree and logged with `logread -e mg1300-usb`; what it means is still open in #8.

**Not tested on hardware.** Which switch position reads `hi`, and whether debugfs shows the switch at all, has to be checked on the device with `mg1300-hwtest gpio` (issue #6) before `boot_level` and `invert` can be trusted. The logic is covered by `tests/switch.sh`, which uses stand-ins for `uci`, `ifup` and `ping`.
