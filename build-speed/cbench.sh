#!/bin/bash
# cbench.sh: kernel build timings on the laptop. Clean kernel objects, build with -jN, time it, sample top.
export LIBRARY_PATH=%A/lib:/boot/home/config/non-packaged/lib:/boot/home/config/lib:/boot/system/non-packaged/lib:/boot/system/lib
cd ~/t15585/nvsrc || exit 1
K=generated/objects/haiku/x86_64/release/system/kernel
O=~/cbench; mkdir -p $O
run() { j=$1; tag=$2
	rm -rf "${K:?}"; sync
	( while sleep 5; do top -n 1 -d 2>/dev/null | head -25; echo ----; done ) > $O/top-$tag.txt 2>&1 & tp=$!
	s=$(date +%s.%N)
	{ time jam -q -j$j kernel_x86_64 > $O/jam-$tag.log 2>&1; } 2> $O/time-$tag.txt
	kill $tp; e=$(date +%s.%N)
	echo "$tag -j$j: $(tr '\n' ' ' < $O/time-$tag.txt) rc=$(tail -1 $O/jam-$tag.log | cut -c1-60)"
}
echo "=== $(date) $(git log -1 --format=%h) $(sysinfo | grep -c 'CPU #') CPUs"
jam -q kernel_x86_64 > /dev/null 2>&1   # warm: make sure everything but the kernel is up to date
run 8 j8a; run 8 j8b; run 4 j4; run 1 j1
# incremental: touch one file
touch src/system/kernel/vm/vm.cpp; { time jam -q -j8 kernel_x86_64 > $O/jam-inc.log 2>&1; } 2> $O/time-inc.txt; echo "inc vm.cpp: $(tr '\n' ' ' < $O/time-inc.txt)"
{ time jam -q -j8 kernel_x86_64 > $O/jam-noop.log 2>&1; } 2> $O/time-noop.txt; echo "no-op: $(tr '\n' ' ' < $O/time-noop.txt)"
echo "=== done $(date)"
