#!/bin/sh
# b10.sh <worktree> <outdir>: kernel_x86_64 + bfs of main e9177c259c, and bfs
# of #1718 r6 and r7 (r6 + retry of size changes, attribute writes and
# symlinks), own generated dir. Build only.
W=$1; O=$2; K=kernel_x86_64
export LIBRARY_PATH=/boot/system/lib:/boot/system/develop/lib:/boot/system/non-packaged/lib
mkdir -p $O; cd $W || exit 1
build() {
	v=$1
	git checkout -q -- . && git reset -q --hard && git checkout -q --detach e9177c259c || exit 1
	[ "$2" = none ] || git apply $O/$2 || { echo "$v: $2 does not apply"; exit 1; }
	echo "$v: $(git diff --stat | tail -1)"
	find generated/objects -path '*file_systems/bfs/*' -name '*.o' -delete 2>/dev/null
	find generated/objects -path '*file_systems/bfs/bfs' -type f -delete 2>/dev/null
	s=$(date +%s); (cd generated && jam -q $K bfs > $O/jam-$v.log 2>&1); r=$?
	echo "$v: jam=$r in $(( $(date +%s) - s )) s, bfs warnings $(grep 'warning:' $O/jam-$v.log | grep -c file_systems/bfs)"
	[ $r = 0 ] || { grep -a -B2 -A3 'error' $O/jam-$v.log | head -20; exit 1; }
	B=$(find generated/objects -name bfs -type f -path '*file_systems/bfs/bfs' | head -1)
	KF=$(find generated/objects -name $K -type f -path '*system/kernel/*' | head -1)
	mkdir -p $O/$v && cp $B $O/$v/bfs && cp $KF $O/$v/$K || exit 1
	echo "$v: $K $(md5sum < $O/$v/$K | cut -c1-8) bfs $(md5sum < $O/$v/bfs | cut -c1-8) retry_after_delayed_frees $(nm $O/$v/bfs | grep -c retry_after_delayed_frees) _MarkUnappliedFrees $(nm $O/$v/bfs | grep -c _MarkUnappliedFrees)"
}
build main none
build r6 pr1718-r6.diff
build r7 pr1718-r7.diff
git checkout -q -- . && git reset -q --hard && echo "worktree reset: $(git status --short | grep -v '^??' | wc -l) changes"
