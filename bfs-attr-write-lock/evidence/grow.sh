#!/bin/bash
# grow.sh: small attributes written in two parts. "change" runs first, as "grow" panics without the fix.
W=~/at; exec > $W/grow.log 2>&1
echo "bfs $(md5sum < /boot/system/add-ons/kernel/file_systems/bfs | cut -c1-8)"
echo "== change"; $W/attrgrow $W/g.tmp change; echo "exit $?"; sync
echo "== grow"; sync; $W/attrgrow $W/g.tmp; echo "exit $?"
echo AT-END
