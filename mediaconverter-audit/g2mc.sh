#!/bin/sh
# g2mc.sh name...: jam-build MediaConverter for x86_gcc2 with ~/mct/diffs/<name>.diff ("main" = as is); tree restored.
cd ~/t15585/gatesrc || exit 1
export LIBRARY_PATH="%A/lib:/boot/home/config/non-packaged/lib:/boot/home/config/lib:/boot/system/non-packaged/lib:/boot/system/lib"
N=src/apps/mediaconverter
O=generated/objects/haiku/x86_gcc2/release/apps/mediaconverter
[ -z "$(git status --short $N)" ] || { echo "mediaconverter dirty, stop"; exit 1; }
mkdir -p ~/mct/bin
for n in "$@"; do
	[ $n = main ] || git apply ~/mct/diffs/$n.diff || { echo "$n: apply failed"; continue; }
	rm -rf $O
	jam -q MediaConverter > ~/mct/g2-$n.log 2>&1; rc=$?
	cp $O/MediaConverter ~/mct/bin/MediaConverter_$n 2>/dev/null
	echo "$n: jam rc=$rc binary $(ls $O/MediaConverter 2>/dev/null | wc -l)"
	grep -a "warning:\|error:" ~/mct/g2-$n.log | grep -v multi-char | head -5
	git checkout -q $N; git clean -fdq $N
done
echo "tree dirty: $(git status --short $N | wc -l)"
