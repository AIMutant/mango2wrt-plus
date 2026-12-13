#!/bin/sh
# Runs every test script in this directory (workflow.sh needs bash). New tests are picked up
# by their name, so there is no list to keep in step.
cd "$(dirname "$0")" || exit 1
rc=0
for t in *.sh; do
	case $t in run.sh|workflow.sh) continue ;; esac
	echo "== $t"; sh "./$t" || rc=1
done
echo "== workflow.sh"; bash ./workflow.sh || rc=1
exit $rc
