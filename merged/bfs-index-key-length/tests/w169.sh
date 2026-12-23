#!/bin/bash
# Wait for perf-scaling to release VM 109, then book it and run t169.
cd LOCAL
export SCRATCH=LOCAL
export SCRATCH0=LOCAL
C=$SCRATCH0/t15585/COORDINATION.md
echo "- 2026-12-19 $(date +%H:%M) nvmm-audit (alan-be): VM 109 QUEUED after perf-scaling (t169, about 1.5 h: 32-bit build + A/B of the bfs index key-length fix on the scratch disk, own snapshot). My 11:23 queue line missed bfs-reset's release; perf-scaling has it now, no conflict." >> $C
start=$(wc -l < $C)
while :; do
	if tail -n +$((start+1)) $C | grep -q "perf-scaling.*VM 109 RELEASED"; then break; fi
	sleep 60
done
sleep 30
last=$(grep "VM 109" $C | tail -n 1)
echo "seen: $last"
case "$last" in *RELEASED*) ;; *) echo "VM 109 taken again: t169 NOT started"; exit 1;; esac
echo "- 2026-12-19 $(date +%H:%M) nvmm-audit (alan-be): VM 109 BOOKED (queued run) for about 1.5 h: t169, 32-bit build + A/B of the bfs index key-length fix, own snapshot nvmm169-claude." >> $C
sleep 20
grep "VM 109" $C | tail -n 1 | grep -q "nvmm-audit (alan-be): VM 109 BOOKED (queued run)" || { echo "someone else booked meanwhile: t169 NOT started"; exit 1; }
bash b169/t169.sh > b169/t169.out 2>&1
grep -v "null byte" b169/t169.out | grep -v "^rmattr: error removing attribute i32 from t/s" | tail -50 | cut -c1-200
