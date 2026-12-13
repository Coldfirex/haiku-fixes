#!/bin/sh
# vfsstress.sh <cycles> : VFS refcount stress on the scratch crash disk.
# Each cycle: mount, 8 walker threads for 20 s; at 5 s a plain unmount (must
# fail busy); then a clean unmount after the walkers (FORCE=1: forced unmount
# at 12 s under the walkers instead); checkfs every 5th cycle. Stops at the
# first unexpected result.
DEV=/dev/disk/scsi/0/0/0/raw
M=/perfmnt
W=~/perf/vfswalk
N=${1:-50}
FORCE=${FORCE:-0}	# 1: forced unmount under load (stock 2027-1 panics: acquire_vnode node wasn't used)
# safety: the scratch disk must not be the boot disk or mounted elsewhere
df | grep -q "$DEV" && { df | grep "$DEV" | grep -qv " $M" && { echo "ABORT: $DEV mounted elsewhere"; exit 1; }; }
case "$(df /boot | tail -1)" in *scsi/0/0/0/raw*) echo "ABORT: boot disk"; exit 1;; esac
unmount $M 2>/dev/null
mkfs -q -t bfs $DEV perftest > /dev/null 2>&1 || { echo "mkfs failed"; exit 1; }
mkdir -p $M
mount $DEV $M || { echo "mount failed"; exit 1; }
$W $M 1 1 populate > /dev/null
unmount $M || { echo "clean unmount failed"; exit 1; }
for c in $(seq 1 $N); do
	mount $DEV $M || { echo "cycle $c: mount failed"; exit 1; }
	$W $M 8 20 > /tmp/vfswalk.out 2>&1 &
	WP=$!
	sleep 5
	if unmount $M 2>/dev/null; then echo "cycle $c: plain unmount under load SUCCEEDED (unexpected)"; fi
	if [ $FORCE = 1 ]; then sleep 7; unmount -f $M 2>/dev/null || echo "cycle $c: forced unmount failed"; fi
	wait $WP; RC=$?
	[ $FORCE = 1 ] || unmount $M || { echo "cycle $c: clean unmount after walkers failed"; exit 1; }
	if [ $RC -gt 1 ]; then echo "cycle $c: walker exit $RC"; cat /tmp/vfswalk.out; exit 1; fi
	grep -q "unexpected errors" /tmp/vfswalk.out || { echo "cycle $c: walker no summary"; cat /tmp/vfswalk.out; exit 1; }
	if [ $((c % 5)) = 0 ]; then
		mount $DEV $M && sleep 1 && checkfs -c $M > /tmp/checkfs.out 2>&1; R=$?
		unmount $M
		grep -q "blocks could be freed\|errors\|corrupt" /tmp/checkfs.out && { echo "cycle $c: checkfs:"; cat /tmp/checkfs.out; }
		echo "cycle $c: $(tail -1 /tmp/vfswalk.out) checkfs rc $R"
	fi
done
# final plain (non-forced) run: no unmount until the walkers exit, then clean unmount
mount $DEV $M && $W $M 8 60 && unmount $M && echo "final 60 s walk + clean unmount OK"
mount $DEV $M && checkfs -c $M | tail -3; unmount $M
echo VFSSTRESS-DONE
