#!/bin/sh
# g2mp.sh name...: jam-build MediaPlayer, from ~/g2-<name>.tgz, with gcc2; tree restored.
cd ~/t15585/gatesrc || exit 1
export LIBRARY_PATH="%A/lib:/boot/home/config/non-packaged/lib:/boot/home/config/lib:/boot/system/non-packaged/lib:/boot/system/lib"
O=generated/objects/haiku/x86_gcc2/release/apps/mediaplayer
[ -z "$(git status --short src/apps/mediaplayer)" ] || { echo "mediaplayer dirty, stop"; exit 1; }
T=MediaPlayer
for n in "$@"; do
	tar xzmf ~/g2-$n.tgz && rm -rf $O
	jam -q $T > ~/g2-$n.log 2>&1; mkdir -p ~/ptest; cp $O/MediaPlayer ~/ptest/MediaPlayer_$n 2>/dev/null; echo "$n: jam rc=$? objects $(find $O -name "*.o" 2>/dev/null | wc -l), binary $(ls $O/MediaPlayer 2>/dev/null | wc -l)"
	grep -a "warning:\|error:" ~/g2-$n.log | grep -v multi-char | head -5
	git checkout -q src/apps/mediaplayer; git clean -fdq src/apps/mediaplayer
done
echo "tree dirty: $(git status --short src/apps/mediaplayer | wc -l)"
