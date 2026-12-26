#!/bin/sh
# b7.sh <worktree> <outdir> <arch>: #1718 controls for the blocks lost after the test-only unmount kick. mk = main + mainkick.diff (kick + 500 ms delay at the end of the log write), r5k0 = r5 + kick (no delay), r5k = r5 + delay + kick.
# e9177c259c in the worktree (own generated dir). Variants:
#   r4d = r4 + test delay, r5d = r5 + test delay, r5 = r5 (to be pushed).
# The test delay (never pushed) sleeps 500 ms in _WriteTransactionToLog()
# right before AssignBusyRuns(), the last allocator call of a log write, so
# that an unmount during the idle flush hits the window reliably. It logs
# "bfs-test: log write delay" once, to prove it is in the binary and ran.
# arch: x86_64 (kernel_x86_64) or x86 (kernel_x86, run on x86_gcc2h).
W=$1; O=$2; A=$3; K=kernel_$A
export LIBRARY_PATH=/boot/system/lib:/boot/system/develop/lib:/boot/system/non-packaged/lib
mkdir -p $O; cd $W || exit 1
J=src/add-ons/kernel/file_systems/bfs/Journal.cpp
delay() {
	sed -i 's|^\t\tfVolume->Allocator().AssignBusyRuns(logEntry->Sequence());$|\t\t{ static int32 sTestDelay = 0; if (atomic_add(\&sTestDelay, 1) == 0) dprintf("bfs-test: log write delay 500 ms\\n"); snooze(500000); }\n&|' $J
	[ "$(grep -c 'bfs-test: log write delay' $J)" = 1 ] || { echo "delay not inserted"; exit 1; }
}
build() {
	v=$1; shift
	git checkout -q -- . && git reset -q --hard && git checkout -q --detach e9177c259c || exit 1
	[ "$1" = none ] || git apply $O/$1 || { echo "$v: $1 does not apply"; exit 1; }
	[ "$2" = delay ] && delay
	[ "$3" = none ] || git apply $O/$3 || { echo "$v: $3 does not apply"; exit 1; }
	echo "$v: $(git diff --stat | tail -1)"
	find generated/objects -path '*file_systems/bfs/*' -name '*.o' -delete 2>/dev/null
	find generated/objects -path '*file_systems/bfs/bfs' -type f -delete 2>/dev/null
	s=$(date +%s); (cd generated && jam -q $K bfs > $O/jam-$v.log 2>&1); r=$?
	echo "$v: jam=$r in $(( $(date +%s) - s )) s, bfs warnings $(grep 'warning:' $O/jam-$v.log | grep -c file_systems/bfs)"
	[ $r = 0 ] || { grep -a -B2 -A3 'error' $O/jam-$v.log | head -20; exit 1; }
	B=$(find generated/objects -name bfs -type f -path '*file_systems/bfs/bfs' | head -1)
	KF=$(find generated/objects -name $K -type f -path '*system/kernel/*' | head -1)
	mkdir -p $O/$v && cp $B $O/$v/bfs && cp $KF $O/$v/$K || exit 1
	echo "$v: $K $(md5sum < $O/$v/$K | cut -c1-8) bfs $(md5sum < $O/$v/bfs | cut -c1-8) delay-string $(strings $O/$v/bfs | grep -c 'bfs-test: log write delay') kick-string $(strings $O/$v/bfs | grep -c 'bfs-test: unmount kick')"
}
build mk none nodelay mainkick.diff
build r5k0 pr1718-r5.diff nodelay kick.diff
build r5k pr1718-r5.diff delay kick.diff
# the fix is in r5: Uninitialize() unlocks again
grep -A6 '^BlockAllocator::Uninitialize' src/add-ons/kernel/file_systems/bfs/BlockAllocator.cpp | grep -c recursive_lock_unlock
git checkout -q -- . && git reset -q --hard && echo "worktree reset: $(git status --short | grep -v '^??' | wc -l) changes"
