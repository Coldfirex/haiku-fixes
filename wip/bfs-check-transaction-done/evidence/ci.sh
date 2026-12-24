#!/bin/sh
# ci.sh prep|err|check: checkfs when the log write of the bitmap repair
# fails (CheckVisitor::WriteBackCheckBitmap() and transaction.Done()).
# The test drive is a 20 GiB NVMe disk (a blkdebug drive in the err boot).
# prep: BFS with 1 KiB blocks (2560 bitmap blocks, so the repair batches
# more than half the log and writes it), a few files, then 1 KiB of extra
# bits in an unused part of the bitmap; checkfs -c must count 8192 blocks
# that could be freed. LOGSECTORS = the next log blocks, for the err boot.
# err: mount, checkfs with repair; the log write fails.
# check: mount (replay), checkfs -c: the bitmap was not repaired.
M=/mnt/ci; mkdir -p $M
DEV=""; N=0; for d in /dev/disk/nvme/*/raw; do [ "$(dd if=$d bs=1048576 skip=20479 count=2 2>/dev/null | wc -c)" -eq 1048576 ] && { DEV=$d; N=$((N+1)); }; done
[ $N -le 1 ] || { echo "SEVERAL 20 GiB NVMe DISKS"; exit 1; }
[ -n "$DEV" ] || { echo "NODEV"; exit 1; }
df | grep -q "$(dirname $DEV)" && { echo "MOUNTED ALREADY"; exit 1; }
u32() { od -An -tu4 -j $1 -N4 $DEV | tr -d ' '; }
u16() { od -An -tu2 -j $1 -N2 $DEV | tr -d ' '; }
umnt() { local i=1; while [ $i -le 60 ]; do timeout 120 unmount $M 2>/dev/null && { [ $i = 1 ] || echo "unmount took $i tries"; return 0; }; sleep 2; i=$((i+1)); done; unmount $M; }
mark() { wc -l < /var/log/syslog | tr -d ' ' > ~/jr/ci-mark; }
since() { tail -n +$(( $(cat ~/jr/ci-mark) + 1 )) /var/log/syslog | grep -a "bfs\|journal\|transaction\|could not write\|bitmap\|CheckVisitor\|PANIC\|panic\|nvme" | sed 's/^[^]]*] //' | sort | uniq -c | sort -rn | head -25; }
cf() { timeout 900 checkfs $1 $M > ~/jr/ci-cf.txt 2>&1; echo "checkfs $1 exit $?"; tr "\r" "\n" < ~/jr/ci-cf.txt | grep -av "nodes processed" | grep -a .; }
echo "device $DEV"
case $1 in
prep)
	mkfs -t bfs -q -o "block_size 1024" $DEV ci > /dev/null 2>&1 || { echo "MKFS FAILED"; exit 1; }
	mount -t bfs $DEV $M || { echo "MOUNT FAILED"; exit 1; }
	head -c 300000 /dev/urandom > ~/jr/ci-data
	mkdir $M/before && cp ~/jr/ci-data $M/before/data && sync && umnt || { echo "PREP FAILED"; exit 1; }
	BS=$(u32 552); NB=$(u32 560); SHIFT=$(u32 588); LAG=$(u32 600); LST=$(u16 604); LLEN=$(u16 606)
	NBM=$(( (NB + BS * 8 - 1) / (BS * 8) )); LOG=$(( (LAG << SHIFT) + LST ))
	echo "PREP bs $BS blocks $NB bitmap blocks $NBM (1..$NBM) log $LOG..$((LOG + LLEN - 1)) ($LLEN)"
	[ $BS = 1024 ] && [ $NBM -gt 2100 ] && [ $LLEN = 4096 ] || { echo "PREP FAILED: layout"; exit 1; }
	# extra bits: the second last bitmap block covers the end of the disk,
	# which nothing uses on a nearly empty volume
	B=$(( NBM - 1 ))
	[ "$(dd if=$DEV bs=$BS skip=$B count=1 2>/dev/null | od -v -An -tx1 | tr -d ' \n' | tr -d 0)" = "" ] || { echo "PREP FAILED: bitmap block $B in use"; exit 1; }
	perl -e 'print "\xff" x 1024' | dd of=$DEV bs=$BS seek=$B count=1 conv=notrunc 2>/dev/null
	echo "extra bits: bitmap block $B set to 0xff"
	mount -t bfs $DEV $M || { echo "MOUNT FAILED"; exit 1; }
	cf -c; umnt
	LOGEND=$(u32 616); NEXT=$(( LOG + LOGEND % LLEN ))
	echo "LOGSECTORS $(( NEXT * BS / 512 )) $(( (NEXT + 1) * BS / 512 )) $(( (NEXT + 2) * BS / 512 )) $(( (NEXT + 3) * BS / 512 ))"
	echo "PREP OK"
	sync;;
err)
	mark
	mount -t bfs $DEV $M || { echo "MOUNT FAILED"; exit 1; }
	echo "syslog before checkfs:"; since; mark
	cf ""
	touch $M/ro-test 2>/dev/null; echo "write after checkfs: rc $?"
	umnt; echo "unmount rc $?"
	df | grep -q " $M\$\|$M " && echo "STILL MOUNTED"
	echo "--- syslog since checkfs:"; since;;
check)
	mark
	mount -t bfs $DEV $M || { echo "MOUNT FAILED (replay)"; since; exit 1; }
	cmp -s ~/jr/ci-data $M/before/data && echo "before/data: intact" || echo "before/data: DAMAGED"
	cf -c
	umnt; echo "unmount rc $?"
	echo "--- syslog since mount:"; since;;
esac
