#!/bin/sh
# mpbuild108.sh <diff> <name>: build MediaPlayer in ~/t15585/allsrc as is and with <diff>; restore the tree.
# Results: ~/ptest/MediaPlayer_main, ~/ptest/MediaPlayer_<name>
export LIBRARY_PATH=%A/lib:/boot/home/config/non-packaged/lib:/boot/home/config/lib:/boot/system/non-packaged/lib:/boot/system/lib
D=$1; NAME=${2:-fix}
cd ~/t15585/allsrc || exit 1
N=src/apps/mediaplayer
O=generated/objects/haiku/x86_64/release/apps/mediaplayer/MediaPlayer
[ -z "$(git status -s $N)" ] || { echo "mediaplayer dir dirty, stop"; exit 1; }
mkdir -p ~/ptest
trap 'cd ~/t15585/allsrc; git checkout -- $N; sleep 2; find $N -type f -exec touch {} +; echo "tree: $(git status -s $N | wc -l) changed in mediaplayer"' EXIT
if [ ! -f ~/ptest/MediaPlayer_main ]; then
	jam -q MediaPlayer > /tmp/mpb-main.log 2>&1; echo "main jam rc $?"; cp $O ~/ptest/MediaPlayer_main
fi
git apply "$D" || exit 1
sleep 2; find $N -type f -exec touch {} +
jam -q MediaPlayer > /tmp/mpb-$NAME.log 2>&1; echo "$NAME jam rc $?"; cp $O ~/ptest/MediaPlayer_$NAME
grep -iE "warning|error" /tmp/mpb-$NAME.log | head
md5sum ~/ptest/MediaPlayer_main ~/ptest/MediaPlayer_$NAME
