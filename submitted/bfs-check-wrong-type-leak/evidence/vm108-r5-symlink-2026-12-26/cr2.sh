#!/bin/sh
# cr2.sh: cr.sh with a second repairing checkfs right after the first, which frees the blocks the first one left
# volume and are fsynced; the image file is copied as it is then (a power cut) and the log of the copy replayed.
ulimit -n 1024 2>/dev/null; L=$1; N=${2:-6}; D=~/rt; M=/mnt/rt; M2=/mnt/rt2; mkdir -p $D $M $M2; I=$D/img-cr; C=$D/img-copy
um() { local i; for i in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15; do unmount $1 2>/dev/null && return 0; sleep 1; done; echo "UNMOUNT FAILED $1"; return 1; }
echo "=== $L crash: bfs $(md5sum < /boot/system/add-ons/kernel/file_systems/bfs | cut -c1-8)"
for t in $(seq 1 $N); do
	rm -f $I $C; dd if=/dev/zero of=$I bs=1M count=32 2>/dev/null
	mkfs -t bfs -q -o "block_size 2048" $I wt > /dev/null 2>&1; mount -t bfs $I $M || { echo "MOUNT FAILED"; exit 1; }
	for v in $(seq 10 33); do dd if=/dev/urandom of=$M/wt_victim$v bs=1k count=8 2>/dev/null; done
	dd if=/dev/urandom of=$M/big bs=1M count=20 2>/dev/null; sync; um $M || exit 1; diskimage unregister $I >/dev/null 2>&1
	c=0; for v in $(seq 10 33); do c=$((c + $(perl ~/jr/wtn.pl $I wt_victim$v 2>/dev/null))); done
	mount -t bfs $I $M || { echo "MOUNT FAILED"; exit 1; }
	checkfs $M > $D/cf1.out 2>&1; checkfs $M > $D/cf.out 2>&1; rc=$?; f=$(perl ~/jr/crf.pl $M $D/crmd5); cp $I $C
	echo "--- trial $t: damaged $c, checkfs rc=$rc, victims left: $(ls $M | grep -c wt_victim), $f"
	tr '\r' '\n' < $D/cf.out | grep -a 'could be f\|already set\|not alloc'
	mount -t bfs $C $M2 || { echo "COPY MOUNT FAILED"; exit 1; }
	perl ~/jr/crc.pl $M2 $D/crmd5; checkfs -c $M2 > $D/cf2.out 2>&1; echo "copy: checkfs -c rc=$?"; tr '\r' '\n' < $D/cf2.out | grep -av '^ *$'
	um $M2; diskimage unregister $C >/dev/null 2>&1; echo "original (no crash):"; perl ~/jr/crc.pl $M $D/crmd5
	um $M; diskimage unregister $I >/dev/null 2>&1
done
rm -f $I $C; echo "CR-END $L"
