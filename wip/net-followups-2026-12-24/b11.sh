#!/bin/sh
# b11.sh <worktree> <outdir>: kernel_x86_64 + stack + tunnel of main
# bac79fed01, tunnel with the #1792 follow-up (tun.diff), stack with the
# #1794 follow-up (route.diff); own generated dir. Build only.
W=$1; O=$2; K=kernel_x86_64; M=bac79fed019e76064667a069dc19e0b795502f11
export LIBRARY_PATH=/boot/system/lib:/boot/system/develop/lib:/boot/system/non-packaged/lib
mkdir -p $O; cd $W || exit 1
git cat-file -t $M > /dev/null 2>&1 || git fetch -q https://github.com/RenkuOS/Source.git main || exit 1
build() {
	v=$1
	git checkout -q -- . && git reset -q --hard && git checkout -q --detach $M || exit 1
	[ "$2" = none ] || git apply $O/$2 || { echo "$v: $2 does not apply"; exit 1; }
	echo "$v: $(git diff --stat | tail -1)"
	find generated/objects \( -path '*network/stack/*' -o -path '*devices/tunnel/*' \) -name '*.o' -delete 2>/dev/null
	s=$(date +%s); (cd generated && jam -q $K stack tunnel > $O/jam-$v.log 2>&1); r=$?
	echo "$v: jam=$r in $(( $(date +%s) - s )) s, warnings $(grep 'warning:' $O/jam-$v.log | grep -c 'network/stack\|devices/tunnel')"
	[ $r = 0 ] || { grep -a -B2 -A3 'error' $O/jam-$v.log | head -20; exit 1; }
	S=$(find generated/objects -name stack -type f -path '*network/stack/stack' | head -1)
	T=$(find generated/objects -name tunnel -type f -path '*devices/tunnel/tunnel' | head -1)
	KF=$(find generated/objects -name $K -type f -path '*system/kernel/*' | head -1)
	mkdir -p $O/$v && cp $S $O/$v/stack && cp $T $O/$v/tunnel && cp $KF $O/$v/$K || exit 1
	echo "$v: $K $(md5sum < $O/$v/$K | cut -c1-8) stack $(md5sum < $O/$v/stack | cut -c1-8) tunnel $(md5sum < $O/$v/tunnel | cut -c1-8)"
}
build main none
build tun tun.diff
build route route.diff
git checkout -q -- . && git reset -q --hard && echo "worktree reset: $(git status --short | grep -v '^??' | wc -l) changes"
