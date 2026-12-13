#!/bin/sh
cd "$(dirname "$0")" || exit 1
rc=0
for t in static.sh switch.sh gl-upgrade.sh selftest.sh wiki.sh config-migration.sh sniffer.sh theme.sh adblock.sh release-assets.sh release-notes.sh usb-power.sh; do
	echo "== $t"; sh "./$t" || rc=1
done
echo "== workflow.sh"; bash ./workflow.sh || rc=1
exit $rc
