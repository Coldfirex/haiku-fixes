#!/bin/sh
# nvsoak.sh <rounds>: on VM 108 with the reset-fix test driver: per round, format the QEMU NVMe
# scratch disk, then with "nvme_stall reset" active run 4 writers (64 MB each) and 1 reader
# (64 MB, cold cache) at once; report time, resets and resubmissions, and verify every md5.
R=$1; N=$HOME/t15585/nvt; D=/dev/disk/nvme/0/raw; M=/nvt
[ "$(ls /dev/disk/nvme)" = 0 ] || { echo "unexpected NVMe devices; stopping"; exit 1; }
[ -s $N/src.bin ] || dd if=/dev/urandom of=$N/src.bin bs=1048576 count=256 2>/dev/null
for k in 0 1 2 3 4; do dd if=$N/src.bin of=$N/part$k bs=1048576 skip=$((k * 48)) count=64 2>/dev/null; md5sum < $N/part$k | cut -c1-32 > $N/part$k.md5; done
fails=0
for r in $(seq 1 $R); do
	df | grep -q "/dev/disk/nvme" && unmount $M
	mkfs -t bfs -q $D nvtest > /dev/null 2>&1; mkdir -p $M; mount -t bfs $D $M || { echo "round $r: format/mount failed"; exit 1; }
	cp $N/part4 $M/r && sync && unmount $M && mount -t bfs $D $M || { echo "round $r: reader setup failed"; exit 1; }
	SL=$(wc -l < /var/log/syslog); rm -f $N/done* $N/rsum
	$N/kdlcmd "nvme_stall reset"; s=$(date +%s)
	for k in 0 1 2 3; do ( dd if=$N/part$k of=$M/w$k bs=1048576 2>/dev/null; sync; echo ok > $N/done$k ) & done
	( md5sum < $M/r | cut -c1-32 > $N/rsum; echo ok > $N/done4 ) &
	while [ $(ls $N/done* 2>/dev/null | wc -l) -lt 5 ] && [ $(( $(date +%s) - s )) -lt 200 ]; do sleep 1; done
	e=$(( $(date +%s) - s )); n=$(ls $N/done* 2>/dev/null | wc -l)
	$N/kdlcmd "nvme_stall 0"
	if [ $n -lt 5 ]; then echo "round $r: only $n of 5 done after $e s: HUNG"; exit 2; fi
	log=$(tail -n +$((SL + 1)) /var/log/syslog)
	resets=$(echo "$log" | grep -a -c "command timed out, resetting"); resub=$(echo "$log" | grep -a -c "resubmitting"); errs=$(echo "$log" | grep -a -c "failed\|PANIC\|error")
	unmount $M; mount -t bfs $D $M; ok=0
	for k in 0 1 2 3; do [ "$(md5sum < $M/w$k | cut -c1-32)" = "$(cat $N/part$k.md5)" ] && ok=$((ok + 1)); done
	[ "$(cat $N/rsum)" = "$(cat $N/part4.md5)" ] && ok=$((ok + 1))
	[ $ok = 5 ] || fails=$((fails + 1))
	echo "round $r: all done in $e s, resets $resets, resubmitted $resub, error lines $errs, md5 ok $ok/5"
	unmount $M
done
echo "soak: $R rounds, $fails with data mismatches"
