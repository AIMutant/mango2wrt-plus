#!/bin/sh
# Runs ShellCheck over every shell script of the repository, as the CI runs it.
# Warnings fail; settings in .shellcheckrc. Needs shellcheck 0.11 (release binary, see .github/workflows/test.yml, or pip install shellcheck-py==0.11.0.1).
cd "$(dirname "$0")/.." || exit 1
list=$(mktemp); trap 'rm -f "$list"' EXIT
git ls-files | while IFS= read -r f; do
	[ -f "$f" ] || continue
	case $f in rootfs/etc/rc.d/*|tests/workflow.sh) continue ;; esac
	case $f in
		rootfs/etc/uci-defaults/*|rootfs/etc/board.d/*|rootfs/etc/rc.button/*|rootfs/etc/hotplug.d/*) echo "$f" ;;
		*) head -c 40 "$f" | grep -qE '^#!.*(/sh|ash)' && echo "$f" ;;
	esac
done > "$list"
echo "$(wc -l < "$list") scripts"
rc=0
xargs shellcheck -S warning < "$list" || rc=1
shellcheck -s bash -S warning tests/workflow.sh || rc=1
exit $rc
