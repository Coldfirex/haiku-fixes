#!/bin/bash
# Build-check the rebased tcp module. $1 = tree with generated/, $2 = label, $3 = jam target, $4 = optional prefix (setarch x86)
T=$1; L=$2; W=~/nl2/tcp1204-$L; O=~/nl2/tcp1204-obj-$L
export LIBRARY_PATH=$LIBRARY_PATH:/boot/system/lib
cd $T || exit 1
echo "tree $T at $(git log -1 --format=%h)"
[ -d $W ] && git worktree remove --force $W
git worktree add -q --detach $W HEAD || exit 1
(cd $W && git apply --whitespace=nowarn ~/nl2/t1204/delta.patch) || { echo "APPLY FAILED"; git worktree remove --force $W; exit 1; }
F=$W/src/add-ons/kernel/network/protocols/tcp/TCPEndpoint.cpp
ln -s $T/generated $W/generated
rm -rf $O; mkdir -p $O
$4 jam -q -n -dx -a $3 2>/dev/null | grep -E " -c .*protocols/tcp/[A-Za-z_]+\.cpp" > $O/cmds.txt
echo "tcp compile commands: $(wc -l < $O/cmds.txt)"
fail=0; n=0
cd $W
while read -r line; do
	src=$(echo "$line" | grep -oE 'protocols/tcp/[A-Za-z_]+\.cpp' | head -1)
	obj=$O/$(basename $src .cpp).o
	cmd=$(echo "$line" | sed -E "s#-o \"?[^ \"]+\.o\"?#-o $obj#")
	if ! eval "$4 $cmd" > $obj.log 2>&1; then echo "FAILED: $src"; grep -v "In file\|from " $obj.log | head -8; fail=1; fi
	w=$(grep -c "warning:" $obj.log); [ $w -gt 0 ] && { echo "$src: $w warnings"; grep "warning:" $obj.log | head -3; }
	n=$((n+1))
done < $O/cmds.txt
echo "objects built: $(ls $O/*.o 2>/dev/null | wc -l) of $n"
[ $fail = 0 ] && [ $n -gt 0 ] && echo "BUILD OK"
cd ~; rm -f $W/generated; (cd $T && git worktree remove --force $W)
