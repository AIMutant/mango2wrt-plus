#!/bin/sh
# Switches for on and off (#228): where they are, that they act at once, and that a card whose
# settings are needed first opens them instead of saying "on" too early.
ROOT=$(cd "$(dirname "$0")/.." && pwd)
R=$ROOT/rootfs/www/luci-static/resources
V=$R/view/mg1300
CSS=$ROOT/rootfs/www/luci-static/controlroom/cascade.css
FAIL=0
ok()   { echo "ok   $1"; }
fail() { echo "FAIL $1"; FAIL=1; }

T=$R/mg1300/toggle.js
grep -q "'role': 'switch'" "$T" && grep -q "'type': 'checkbox'" "$T" && ok "switch: a checkbox with role=switch" || fail "switch: role"
grep -q "el.disabled = true" "$T" && grep -q "if (!res) el.checked = !want" "$T" && ok "switch: disabled while busy, back on a failed answer" || fail "switch: busy and back"

# every place of the issue's table
grep -q "vs.power(v, () => this.refreshVpn())" "$V/home.js" && ok "start page: the VPN tile has the switch in its head" || fail "start page VPN switch"
grep -q "toggle.input(v.position === 'on' || !!v.up" "$R/mg1300/vpnstate.js" && ! grep -q "_('Turn on'), () => done" "$R/mg1300/vpnstate.js" && ok "VPN: a switch instead of Turn on / Turn off" || fail "VPN switch"
grep -q "vs.power(" "$V/tunnels.js" && grep -q "vs.power(" "$R/view/dashboard/include/26_vpn.js" && ok "VPN switch also on the page Tunnels and the dashboard" || fail "VPN switch on the other pages"
grep -q "toggle.input(!!g.on, _('Guest Wi-Fi')" "$V/guest.js" && ! grep -q "_('Turn off') : _('Turn on')" "$V/guest.js" && ok "guest Wi-Fi: a switch" || fail "guest Wi-Fi switch"
grep -q "toggle.input(!!k.enabled" "$V/uplink.js" && ! grep -q "Do not use for now" "$V/uplink.js" && ok "Wi-Fi uplink: a saved network is on or off by a switch" || fail "saved network switch"
grep -q "'role': 'switch', 'class': 'mg1300-switch', 'id': 'mg1300-uplink-hide-locked'" "$V/uplink.js" && ok "Wi-Fi uplink: the password filter is a switch" || fail "filter switch"
grep -q "const flag = (label, on, fn, help) => toggle.row(" "$V/uplink.js" && ok "Wi-Fi uplink: options that act at once are switches" || fail "uplink options"

# More functions: on opens the settings, Save turns it on; off at once
X=$V/extras.js
for c in "_('LEDs by state')" "_('WireGuard server')" "_('Dynamic DNS')"; do
	grep -q "toggle.input(.*$c, want => want ? this.open(box)" "$X" && ok "more functions: $c opens its settings when turned on" || fail "more functions: $c"
done
grep -q "const sw = toggle.input(!!c.enabled, title, want => want ? this.open(box)" "$X" && ok "schedule: a switch per line" || fail "schedule switch"
grep -q "toggle.input(!!w.random_bssid" "$R/view/mg1300/mywifi.js" && grep -q "toggle.row(!!u.usb2_only" "$X" && grep -q "toggle.row(l.wanport === 'lan'" "$X" && ok "random address (My Wi-Fi), USB 2.0, WAN socket act at once" || fail "direct switches: random address, USB, WAN socket"
n=$(grep -c "_('Save and turn on')" "$X"); [ "$n" -ge 4 ] && ok "more functions: Save and turn on while off ($n)" || fail "more functions: Save and turn on ($n)"
grep -q "settings(on, body)" "$X" && grep -q "'hidden': on ? null : ''" "$X" && ok "more functions: the settings of a card that is off stay hidden" || fail "hidden settings"
! grep -qE "_\('Turn (on|off)'\)" "$V"/*.js && ok "no Turn on / Turn off buttons left on the Travel pages" || fail "Turn on / Turn off buttons left"

# the look: Control Room only, three variants, visible focus
grep -q 'input\[type="checkbox"\]\[role="switch"\] {' "$CSS" && grep -q 'role="switch"\]:checked::after' "$CSS" && grep -q ':root\[data-cr="mono"\] input\[type="checkbox"\]\[role="switch"\]:checked' "$CSS" && grep -q 'role="switch"\]:focus-visible' "$CSS" && ok "theme draws the switch (on, off, mono, focus)" || fail "theme switch"

# one size everywhere: Bootstrap's action cells give their children flex 1 1 4em
grep -q "position: relative; flex: 0 0 auto !important;" "$CSS" && grep -q "min-width: 2.9em !important; max-width: 2.9em !important;" "$CSS" && ok "switch: the same width everywhere, also in a table's action cell" || fail "switch width"
grep -q "k.active ? E('span', { 'class': 'btn cbi-button', 'aria-hidden': 'true', 'style': 'visibility:hidden' }" "$V/uplink.js" && ok "saved networks: the switches stand in one column" || fail "uplink switch column"
grep -q ".table .tr > .td { align-self: stretch; }" "$CSS" && ok "tables as cards: no dark gap under a short cell" || fail "cards stretch"

exit $FAIL
