#!/bin/bash
# Rerun "nltest sockmsg 1048576" on VM 109, x86 secondary arch, fixed and stock library, 5 times each with 120 s,
# after the PR 1039 test released the VM. Run 3 of suite32 had one KILL (60 s) there with the fixed library.
S=/c/Users/Alan/AppData/Local/Temp/claude/ca7dd5780012f1f0/6fd6e46e-2c50-4c23-87e4-b7a3508b9f30/scratchpad
O=$S/hf/libnetapi-audit/build32/sockmsg-x86-rerun.txt; : > $O
while ! grep -q " done$" $S/hf/review-round-2026-12-11/udp1039-systest.txt 2>/dev/null; do sleep 30; done; sleep 30
timeout 1500 $S/vm109.sh 'W=/boot/home/nltest32; cd $W/bin-x86 || exit 1; sysdirs=/boot/home/config/non-packaged/lib:/boot/system/non-packaged/lib:/boot/system/lib; for v in fixed stock; do export LIBRARY_PATH=$W/lib-x86-$v:$sysdirs; for i in 1 2 3 4 5; do s=$(date +%s); out=$(setarch x86 timeout -s KILL 120 ./nltest sockmsg 1048576 2>&1); r=$?; echo "$v #$i: exit $r, $(( $(date +%s) - s )) s: $out"; done; done' 2>&1 < /dev/null | grep -v 'WARN\|vulner\|upgraded' >> $O
echo "done" >> $O
