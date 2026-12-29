#!/bin/sh
# shr.sh <label>: files xl_a and xl_b own the same blocks; after a first repair xl_a is deleted and checkfs runs at
# once, while its frees are still pending. xl_b's blocks must be used afterwards; new files must not change xl_b.
L=$1; D=~/rt; M=/mnt/rt; mkdir -p $D $M; I=$D/img-xl
um() { local i; for i in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15; do unmount $M 2>/dev/null && return 0; sleep 1; done; echo "UNMOUNT FAILED"; return 1; }
cf() { echo "--- checkfs $*"; checkfs $* $M > $D/cf.out 2>&1; rc=$?; tr '\r' '\n' < $D/cf.out | grep -av '^ *$'; echo "checkfs rc=$rc"; }
echo "=== $L shared blocks: bfs $(md5sum < /boot/system/add-ons/kernel/file_systems/bfs | cut -c1-8)"
for t in 1 2 3; do
	rm -f $I; dd if=/dev/zero of=$I bs=1M count=32 2>/dev/null; mkfs -t bfs -q -o "block_size 2048" $I wt > /dev/null 2>&1
	mount -t bfs $I $M || { echo "MOUNT FAILED"; exit 1; }
	dd if=/dev/urandom of=$M/xl_a bs=1k count=256 2>/dev/null; dd if=/dev/urandom of=$M/xl_b bs=1k count=256 2>/dev/null; sync
	um || exit 1; diskimage unregister $I >/dev/null 2>&1; x=$(perl ~/jr/xl.pl $I xl_a xl_b); mount -t bfs $I $M || { echo "MOUNT FAILED"; exit 1; }
	echo "##### trial $t: linked $x, same contents: $([ "$(md5sum < $M/xl_a)" = "$(md5sum < $M/xl_b)" ] && echo yes || echo NO)"
	echo "first repair (frees the old blocks of xl_b):"; cf; sync; sleep 4
	s=$(md5sum < $M/xl_b); rm $M/xl_a; echo "right after rm xl_a:"; cf; echo "next check:"; cf -c
	i=0; while [ $i -lt 400 ]; do i=$((i+1)); dd if=/dev/urandom of=$M/n$i bs=1k count=256 2>/dev/null || break; done; sync
	um; diskimage unregister $I >/dev/null 2>&1; mount -t bfs $I $M || { echo "REMOUNT FAILED"; exit 1; }
	[ "$s" = "$(md5sum < $M/xl_b)" ] && echo "SHR RESULT: xl_b intact" || echo "SHR RESULT: xl_b CHANGED"; cf -c; um; diskimage unregister $I >/dev/null 2>&1
done
for t in 1 2 3; do
	rm -f $I; dd if=/dev/zero of=$I bs=1M count=32 2>/dev/null; mkfs -t bfs -q -o "block_size 2048" $I wt > /dev/null 2>&1
	mount -t bfs $I $M || { echo "MOUNT FAILED"; exit 1; }
	dd if=/dev/urandom of=$M/xl_a bs=1k count=256 2>/dev/null; dd if=/dev/urandom of=$M/xl_b bs=1k count=256 2>/dev/null; sync
	um || exit 1; diskimage unregister $I >/dev/null 2>&1; x=$(perl ~/jr/xl.pl $I xl_a xl_b); mount -t bfs $I $M || { echo "MOUNT FAILED"; exit 1; }
	echo "##### both deleted, trial $t: linked $x"; echo "first repair (frees the old blocks of xl_b):"; cf; sync; sleep 4
	df $M | grep -i "free blocks"; rm $M/xl_a $M/xl_b; df $M | grep -i "free blocks"; echo "right after rm of both, check only:"; cf -c; sync; sleep 4; echo "next check only, log written:"; cf -c; echo "next repair:"; cf; df $M | grep -i "free blocks"; echo "next check after the repair:"; cf -c
	um; diskimage unregister $I >/dev/null 2>&1
done
for t in 1 2 3; do
	rm -f $I; dd if=/dev/zero of=$I bs=1M count=32 2>/dev/null; mkfs -t bfs -q -o "block_size 2048" $I wt > /dev/null 2>&1
	mount -t bfs $I $M || { echo "MOUNT FAILED"; exit 1; }
	for f in a b c; do dd if=/dev/urandom of=$M/xl_$f bs=1k count=256 2>/dev/null; done; sync
	um || exit 1; diskimage unregister $I >/dev/null 2>&1; x=$(perl ~/jr/xl.pl $I xl_a xl_b)$(perl ~/jr/xl.pl $I xl_a xl_c); mount -t bfs $I $M || { echo "MOUNT FAILED"; exit 1; }
	echo "##### two of three deleted, trial $t: linked $x"; echo "first repair:"; cf; sync; sleep 4; s=$(md5sum < $M/xl_c)
	rm $M/xl_a $M/xl_b; echo "right after rm of two, check only:"; cf -c; echo "next repair:"; cf; echo "next check after the repair:"; cf -c
	[ "$s" = "$(md5sum < $M/xl_c)" ] && echo "SHR RESULT: xl_c intact" || echo "SHR RESULT: xl_c CHANGED"; um; diskimage unregister $I >/dev/null 2>&1
done; echo "syslog:"; cat /var/log/syslog | grep -a "used_blocks is" | tail -n 12
rm -f $I; echo "SHR-END $L"
