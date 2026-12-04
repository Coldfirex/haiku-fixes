#!/bin/sh
# nvsoak2.sh <rounds>: VM 108, reset-fix test driver, QEMU NVMe scratch disk. Round r uses
# 1 + r%6 writers (64 MB each) and 1 cold reader, and a stall mode cycling through:
#   reset (expect 1 reset), 10 s (expect none: shorter than the 30 s timeout),
#   45 s (expect 1 reset), none (expect none). Verifies every md5 and the reset count.
R=$1; N=$HOME/t15585/nvt; D=/dev/disk/nvme/0/raw; M=/nvt
[ "$(ls /dev/disk/nvme)" = 0 ] || { echo "unexpected NVMe devices; stopping"; exit 1; }
for k in 0 1 2 3 4; do [ -s $N/part$k.md5 ] || { echo "missing parts (run nvsoak.sh first)"; exit 1; }; done
fails=0; bad=0
for r in $(seq 1 $R); do
	case $((r % 4)) in 1) mode=reset; exp=1;; 2) mode=10; exp=0;; 3) mode=45; exp=1;; 0) mode=none; exp=0;; esac
	W=$((1 + r % 6))
	df | grep -q "/dev/disk/nvme" && unmount $M
	mkfs -t bfs -q $D nvtest > /dev/null 2>&1; mkdir -p $M; mount -t bfs $D $M || { echo "round $r: format/mount failed"; exit 1; }
	cp $N/part4 $M/r && sync && unmount $M && mount -t bfs $D $M || { echo "round $r: reader setup failed"; exit 1; }
	SL=$(wc -l < /var/log/syslog); rm -f $N/done* $N/rsum
	[ $mode = none ] || $N/kdlcmd "nvme_stall $mode"; s=$(date +%s)
	k=0; while [ $k -lt $W ]; do ( dd if=$N/part$((k % 4)) of=$M/w$k bs=1048576 2>/dev/null; sync; echo ok > $N/done$k ) & k=$((k + 1)); done
	( md5sum < $M/r | cut -c1-32 > $N/rsum; echo ok > $N/doner ) &
	while [ $(ls $N/done* 2>/dev/null | wc -l) -lt $((W + 1)) ] && [ $(( $(date +%s) - s )) -lt 240 ]; do sleep 1; done
	e=$(( $(date +%s) - s )); n=$(ls $N/done* 2>/dev/null | wc -l)
	$N/kdlcmd "nvme_stall 0"
	if [ $n -lt $((W + 1)) ]; then echo "round $r ($mode, $W writers): only $n of $((W + 1)) done after $e s: HUNG"; exit 2; fi
	log=$(tail -n +$((SL + 1)) /var/log/syslog)
	resets=$(echo "$log" | grep -a -c "command timed out, resetting"); resub=$(echo "$log" | grep -a -c "resubmitting")
	feat=$(echo "$log" | grep -a -c "TEST: features set again"); errs=$(echo "$log" | grep -a -c "reset failed\|PANIC\|I/O error\|read failed\|write failed")
	unmount $M; mount -t bfs $D $M; ok=0
	k=0; while [ $k -lt $W ]; do [ "$(md5sum < $M/w$k | cut -c1-32)" = "$(cat $N/part$((k % 4)).md5)" ] && ok=$((ok + 1)); k=$((k + 1)); done
	[ "$(cat $N/rsum)" = "$(cat $N/part4.md5)" ] && ok=$((ok + 1))
	[ $ok = $((W + 1)) ] || fails=$((fails + 1))
	flag=""; [ $resets = $exp ] && [ $feat = $resets ] && [ $errs = 0 ] || { flag=" UNEXPECTED"; bad=$((bad + 1)); }
	echo "round $r ($mode, $W writers): $e s, resets $resets (expected $exp), features $feat, resubmitted $resub, errors $errs, md5 $ok/$((W + 1))$flag"
	unmount $M
done
echo "soak2: $R rounds, $fails with data mismatches, $bad unexpected"
