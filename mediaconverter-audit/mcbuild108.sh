#!/bin/sh
# mcbuild108.sh <diff|-> <name>: build MediaConverter in ~/t15585/allsrc with <diff> applied
# ("-" = as is); restore the tree. Result: ~/mct/bin/MediaConverter_<name>
export LIBRARY_PATH=%A/lib:/boot/home/config/non-packaged/lib:/boot/home/config/lib:/boot/system/non-packaged/lib:/boot/system/lib
D=$1; NAME=${2:-fix}
cd ~/t15585/allsrc || exit 1
N=src/apps/mediaconverter
O=generated/objects/haiku/x86_64/release/apps/mediaconverter
[ -z "$(git status -s $N)" ] || { echo "mediaconverter dir dirty, stop"; exit 1; }
mkdir -p ~/mct/bin
trap 'cd ~/t15585/allsrc; git checkout -- $N; sleep 2; find $N -type f -exec touch {} +; echo "tree: $(git status -s $N | wc -l) changed in mediaconverter"' EXIT
if [ "$D" != "-" ]; then git apply "$D" || exit 1; fi
sleep 2; find $N -type f -exec touch {} +; rm -rf $O
jam -q MediaConverter > /tmp/mcb-$NAME.log 2>&1; echo "$NAME jam rc $?"
cp $O/MediaConverter ~/mct/bin/MediaConverter_$NAME && ls -l ~/mct/bin/MediaConverter_$NAME
grep -iE "warning|error" /tmp/mcb-$NAME.log | grep -v multi-char | head
