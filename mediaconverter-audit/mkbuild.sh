#!/bin/sh
# mkbuild.sh <tree> <arch> <diff> <name> [x86]: build libmedia.so and the ffmpeg media add-on with <diff>
# applied; restore the tree. Results: ~/mct/aenc/<name>/{lib/libmedia.so,ffmpeg}. With "x86": the x86
# secondary architecture of an x86_gcc2 tree.
export LIBRARY_PATH="%A/lib:/boot/home/config/non-packaged/lib:/boot/home/config/lib:/boot/system/non-packaged/lib:/boot/system/lib"
cd ~/t15585/$1 || exit 1
N="src/kits/media headers/private/media src/add-ons/media/plugins/ffmpeg"
[ -z "$(git status --short $N)" ] || { echo "dirs dirty, stop"; exit 1; }
trap 'cd ~/t15585/'$1'; git checkout -q -- $N; git clean -fdq $N; sleep 2; find $N -type f -exec touch {} +; echo "tree dirty: $(git status --short $N | wc -l)"' EXIT
git apply "$3" || exit 1
sleep 2; find $N -type f -exec touch {} +
G=generated/objects/haiku/$2/release
if [ "$5" = x86 ]; then L="<x86>libmedia.so"; F="<x86>ffmpeg"; else L=libmedia.so; F=ffmpeg; fi
rm -rf $G/add-ons/media/plugins/ffmpeg $G/kits/media
jam -q "$L" "$F" > ~/mct/aenc/mkb-$4.log 2>&1; echo "$4 $2 jam rc $?"
mkdir -p ~/mct/aenc/$4/lib
cp $G/kits/media/libmedia.so ~/mct/aenc/$4/lib/ && cp $G/add-ons/media/plugins/ffmpeg/ffmpeg ~/mct/aenc/$4/
ls -l ~/mct/aenc/$4/lib/libmedia.so ~/mct/aenc/$4/ffmpeg | awk '{print $5, $NF}'
grep -a "warning:\|error:" ~/mct/aenc/mkb-$4.log | grep -v "multi-char\|Message.cpp\|MessageAdapter" | head
