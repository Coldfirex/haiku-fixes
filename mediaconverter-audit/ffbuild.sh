#!/bin/sh
# ffbuild.sh <tree> <arch> <diff> <name> [jam target, default ffmpeg; "<x86>ffmpeg" for the x86 secondary]: build the ffmpeg media add-on with <diff> applied;
# restore the tree. Result: ~/mct/aenc/ffmpeg_<name>
export LIBRARY_PATH="%A/lib:/boot/home/config/non-packaged/lib:/boot/home/config/lib:/boot/system/non-packaged/lib:/boot/system/lib"
cd ~/t15585/$1 || exit 1
N=src/add-ons/media/plugins/ffmpeg
O=generated/objects/haiku/$2/release/add-ons/media/plugins/ffmpeg
[ -z "$(git status --short $N)" ] || { echo "ffmpeg dir dirty, stop"; exit 1; }
trap 'cd ~/t15585/'$1'; git checkout -q -- $N; git clean -fdq $N; sleep 2; find $N -type f -exec touch {} +; echo "tree dirty: $(git status --short $N | wc -l)"' EXIT
git apply "$3" || exit 1
sleep 2; find $N -type f -exec touch {} +; rm -rf $O
jam -q "${5:-ffmpeg}" > ~/mct/aenc/ffb-$4-$2.log 2>&1; echo "$4 $2 jam rc $?"
cp $O/ffmpeg ~/mct/aenc/ffmpeg_$4 && ls -l ~/mct/aenc/ffmpeg_$4 | awk '{print $5, $NF}'
grep -a "warning:\|error:" ~/mct/aenc/ffb-$4-$2.log | grep -v multi-char | head
