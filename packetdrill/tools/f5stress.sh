#!/bin/sh
# F5 stress: 30 cycles of forced unmount under poll() on FIFOs and plain
# files, with a holder; every process must end; checkfs after remount.
DEV=${DEV:-/dev/disk/usb/0/0/raw}; MNT=/f5test; T=~/pd/tuntest; fail=0
mkfs -q -t bfs $DEV f5test > /dev/null 2>&1 < /dev/null
mkdir -p $MNT
for i in $(seq 1 30); do
	mount -t bfs $DEV $MNT || { echo "cycle $i: mount failed"; fail=$((fail+1)); continue; }
	rm -f $MNT/p1 $MNT/p2; mkfifo $MNT/p1 $MNT/p2; echo data > $MNT/f
	pids=""
	for f in p1 p1 p2; do $T poll $MNT/$f > /tmp/f5s.$f.$$ 2>&1 & pids="$pids $!"; done
	$T hold $MNT/p2 3 > /dev/null 2>&1 & pids="$pids $!"
	$T poll $MNT/f > /dev/null 2>&1 & pids="$pids $!"
	case $((RANDOM % 3)) in 0) sleep 0.1;; 1) sleep 0.5;; 2) sleep 1;; esac
	unmount -f $MNT || { echo "cycle $i: unmount -f failed"; fail=$((fail+1)); }
	j=0; while [ $j -lt 40 ]; do alive=0; for p in $pids; do kill -0 $p 2>/dev/null && alive=1; done; [ $alive = 0 ] && break; sleep 0.25; j=$((j+1)); done
	for p in $pids; do kill -0 $p 2>/dev/null && { echo "cycle $i: process $p still running"; kill $p; fail=$((fail+1)); }; done
done
mount -t bfs $DEV $MNT || echo "final mount failed"
checkfs -c $MNT; echo "checkfs exit=$?"
unmount $MNT
echo "failures: $fail"
