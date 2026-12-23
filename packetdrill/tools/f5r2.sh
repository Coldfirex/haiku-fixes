#!/bin/sh
# f5r2.sh <dir> <cycles> [mode:file ...]: #1801 review cases. A 64 MB BFS
# image is the scratch volume. For each cycle and case: mount, create the
# FIFO "p" and the file "f", start "f5r2 <mode> <file> 4", unmount -f after
# a delay, wait for f5r2 (max 50 s), record its output and exit status.
# Default cases: plain:p dup:p fork:p loop:p forkloop:p loop:f forkloop:f.
# plain/dup/fork wait 2 s before the unmount, loop/forkloop 0.1-0.9 s.
# Ends with checkfs -c on the remounted image; the image is removed.
D=$1; N=${2:-10}; shift 2
CASES=${*:-plain:p dup:p fork:p loop:p forkloop:p loop:f forkloop:f}
cd "$D" || exit 1
T=$D/f5r2; MNT=/f5r2; IMG=$D/f5r2.img; fail=0
[ -x $T ] || { echo "no $T"; exit 1; }
rm -f $IMG; dd if=/dev/zero of=$IMG bs=1M count=64 2>/dev/null
DEV=$(diskimage register $IMG 2>&1 | grep -o '/dev/disk/virtual/files/[0-9]*/raw')
[ -e "$DEV" ] || { echo "no image device ($DEV)"; exit 1; }
echo "image $DEV, $N cycles: $CASES"
mkfs -q -t bfs $DEV f5r2 > /dev/null 2>&1 < /dev/null
mkdir -p $MNT
for c in $(seq 1 $N); do
	echo "=== cycle $c"
	for cs in $CASES; do
		mode=${cs%%:*}; file=${cs#*:}
		case $mode in
		loop|forkloop) delay=0.$((RANDOM % 9 + 1));;
		*) delay=2;;
		esac
		mount -t bfs $DEV $MNT || { echo "$cs: mount failed"; fail=$((fail+1)); continue; }
		rm -f $MNT/p $MNT/f; mkfifo $MNT/p; echo data > $MNT/f
		: > /tmp/f5r2.out
		$T $mode $MNT/$file 4 >> /tmp/f5r2.out 2>&1 &
		pid=$!
		sleep $delay
		unmount -f $MNT || { echo "$cs: unmount -f failed"; fail=$((fail+1)); }
		w=0
		while kill -0 $pid 2>/dev/null && [ $w -lt 200 ]; do
			sleep 0.25; w=$((w+1))
		done
		if kill -0 $pid 2>/dev/null; then
			echo "$cs: f5r2 still running after 50 s"; kill $pid
			fail=$((fail+1))
		fi
		wait $pid; r=$?
		[ $r = 0 ] || { echo "$cs: f5r2 exit $r"; fail=$((fail+1)); }
		echo "--- $cs delay $delay exit $r"; cat /tmp/f5r2.out
	done
done
if mount -t bfs $DEV $MNT; then
	checkfs -c $MNT 2>&1; echo "checkfs rc=$?"
	unmount $MNT
else
	echo "final mount failed"; fail=$((fail+1))
fi
diskimage unregister $IMG > /dev/null 2>&1; rm -f $IMG
echo "failures: $fail"
