#!/bin/sh
# mpbuild108b.sh <base.diff> <name>:<diff> ...: build MediaPlayer in ~/t15585/allsrc with base.diff (brings the
# tree's MediaPlayer to current main) as ~/ptest/MediaPlayer_cur, then base + each diff as MediaPlayer_<name>.
# The tree is restored at the end.
export LIBRARY_PATH=%A/lib:/boot/home/config/non-packaged/lib:/boot/home/config/lib:/boot/system/non-packaged/lib:/boot/system/lib
BASE=$1; shift
cd ~/t15585/allsrc || exit 1
N=src/apps/mediaplayer
O=generated/objects/haiku/x86_64/release/apps/mediaplayer/MediaPlayer
[ -z "$(git status -s $N)" ] || { echo "mediaplayer dir dirty, stop"; exit 1; }
restore() { git checkout -- $N; git clean -fdq $N; sleep 2; find $N -type f -exec touch {} +; }
trap 'cd ~/t15585/allsrc; restore; echo "tree: $(git status -s $N | wc -l) changed in mediaplayer"' EXIT
build() {
	git apply "$BASE" || { echo "base does not apply"; exit 1; }
	[ -n "$2" ] && { git apply "$2" || { echo "$1 does not apply"; exit 1; }; }
	sleep 2; find $N -type f -exec touch {} +
	jam -q MediaPlayer > /tmp/mpb-$1.log 2>&1; echo "$1 jam rc $?"
	grep -iE "warning|error" /tmp/mpb-$1.log | head
	cp $O ~/ptest/MediaPlayer_$1; md5sum ~/ptest/MediaPlayer_$1
	restore
}
build cur ""
for nd in "$@"; do build "${nd%%:*}" "${nd#*:}"; done
