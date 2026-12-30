#!/bin/bash
# part.sh ROUNDS LOWSECONDS SWAP_MB: attributes written in pieces, checked against a model. LOWSECONDS 0 = no low memory part.
W=~/at; D=$W/p; rm -rf $W/p; mkdir -p $D; exec > $W/part.log 2>&1; R=${1:-300}; L=${2:-0}
echo "bfs $(md5sum < /boot/system/add-ons/kernel/file_systems/bfs | cut -c1-8)"
echo "== cases, one program"; sync; $W/ptest $D $R 1 | awk '/^FAILED/ { if (++n > 25) next } { print }'; echo "exit ${PIPESTATUS[0]}"
echo "== four programs"; sync; for s in 11 12 13 14; do ($W/ptest $D $R $s > $W/p$s.out 2>&1; echo "exit $?" >> $W/p$s.out) & done; wait; for s in 11 12 13 14; do tail -n 3 $W/p$s.out | tr '\n' ';'; echo; done
if [ $L -gt 0 ]; then echo "== four programs, low memory"; $W/memhog 3 $((L+15)) ${3:-250} > $W/hogp.out 2>&1 & sleep 12; E=$(( $(date +%s) + L )); for s in 1 2 3 4; do (k=0; b=0; while [ $(date +%s) -lt $E ]; do $W/ptest $D 20 $s$k > $W/q$s.out 2>&1 || { b=$((b+1)); cp $W/q$s.out $W/bad$s.out; }; k=$((k+1)); done; echo "worker $s: $k runs, $b bad") & done; wait; cat $W/hogp.out; cat $W/bad[1-4].out 2>/dev/null | head -20; fi
echo "== index"; mkindex -t string test:idx 2>&1; touch $D/i; long=$(printf 'a%.0s' $(seq 3000)); addattr -t string test:idx "$long" $D/i; echo "long: $(query -v /boot 'test:idx=="aaa*"' | grep -c '/p/i$') (1)"; addattr -t string test:idx beta $D/i; echo "old key: $(query -v /boot 'test:idx=="aaa*"' | grep -c '/p/i$') (0), new key: $(query -v /boot 'test:idx=="beta"' | grep -c '/p/i$') (1)"; rmattr test:idx $D/i; echo "removed: $(query -v /boot 'test:idx=="beta"' | grep -c '/p/i$') (0)"; rmindex test:idx
echo "== full volume, small first parts"; sync; rm -f $W/full.img; dd if=/dev/zero of=$W/full.img bs=1048576 count=96 2>/dev/null; mkfs -q -t bfs $W/full.img attrfull 2>&1 | tail -n 2; mkdir -p $W/mnt; mount -t bfs $W/full.img $W/mnt; echo "mount $?"
if df $W/mnt | grep -q full.img; then $W/attrfull $W/mnt 20 | tail -n 8; echo "exit ${PIPESTATUS[0]}"; $W/ptest $W/mnt 100 5 | tail -n 3; sync; checkfs -c $W/mnt > $W/ck3.txt 2>&1; c=$?; tr "\r" "\n" < $W/ck3.txt | grep -vE "^ *$|nodes processed"; echo "checkfs full volume exit $c"; unmount $W/mnt; : > $W/full.img; sync; else echo "FULL NOT MOUNTED"; fi; rm -f $W/full.img
rm -rf $D; sync; checkfs -c /boot > $W/ckp.txt 2>&1; c=$?; tr '\r' '\n' < $W/ckp.txt | grep -vE '^ *$|nodes processed'; echo "checkfs /boot exit $c"
echo AT-END
