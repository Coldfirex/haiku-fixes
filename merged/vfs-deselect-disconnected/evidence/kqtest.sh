#!/bin/sh
# kqtest.sh <dir> <cycles>: #1801 r3 review cases on a fresh 64 MB BFS image.
# exit: a child registers a file of the volume in a kqueue and exits without
#   closing; then unmount WITHOUT -f must work (tried for up to 5 s).
# exec: close-on-exec descriptor registered in a kqueue, exec, the new image
#   reopens the file (same number) and closes it 100 times; then unmount
#   without -f. exit-fifo: the exit case with a file and a FIFO of the
#   volume; exec-fifo: the exec case on a FIFO (KevinAdams05). Ends with
#   checkfs -c.
D=$1; N=${2:-10}
cd "$D" || exit 1
T=$D/kqtest; MNT=/kqt; IMG=$D/kqt.img; fail=0
[ -x $T ] || { echo "no $T"; exit 1; }
rm -f $IMG; dd if=/dev/zero of=$IMG bs=1M count=64 2>/dev/null
DEV=$(diskimage register $IMG 2>&1 | grep -o '/dev/disk/virtual/files/[0-9]*/raw')
[ -e "$DEV" ] || { echo "no image device ($DEV)"; exit 1; }
mkfs -q -t bfs $DEV kqt > /dev/null 2>&1 < /dev/null
mkdir -p $MNT
umnt() { # plain unmount, retried for 5 s; then -f so the run can go on
	for t in 1 2 3 4 5 6 7 8 9 10; do unmount $MNT 2>/tmp/kqu.txt && { echo "unmount ok"; return 0; }; sleep 0.5; done
	echo "unmount FAILED: $(cat /tmp/kqu.txt)"; unmount -f $MNT 2>&1; return 1
}
for c in $(seq 1 $N); do
	for cs in exit exec exit-fifo exec-fifo; do
		mount -t bfs $DEV $MNT || { echo "$cs: mount failed"; fail=$((fail+1)); continue; }
		[ -f $MNT/f ] || echo data > $MNT/f
		[ -p $MNT/p ] || mkfifo $MNT/p
		case $cs in
		exit-fifo) args="exit $MNT/f $MNT/p" ;;
		exec-fifo) args="exec $MNT/p" ;;
		*) args="$cs $MNT/f" ;;
		esac
		out=$($T $args 2>&1); r=$?
		u=$(umnt); ur=$?
		echo "--- cycle $c $cs: exit $r; $u"; echo "$out" | sed 's/^/    /'
		[ $r = 0 ] || fail=$((fail+1)); [ $ur = 0 ] || fail=$((fail+1))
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
