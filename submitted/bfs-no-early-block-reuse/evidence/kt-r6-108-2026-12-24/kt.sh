#!/bin/sh
# kt.sh [rounds] [stray yes|no]: kernel version of bfs_shell design 4
# (checkfs repair vs #1718 pending frees). A 64 MiB disk image on /boot,
# 2 KiB blocks: 300 small files, every second one removed and synced (holes),
# file a (4 MiB) synced; then quickly: rm a, checkfs (repairs: one stray
# bitmap bit set before mounting), cp b (3 MiB), sync, checkfs -c.
# With the bug, b's blocks are freed again at the log write: checkfs -c
# reports them as "not allocated".
R=${1:-5}; STRAY=${2:-yes}; W=~/kt; I=$W/img; M=/mnt/kt
mkdir -p $W $M
[ -f $W/a ] || { dd if=/dev/urandom of=$W/a bs=1M count=4 2>/dev/null
	dd if=/dev/urandom of=$W/b bs=1M count=3 2>/dev/null
	dd if=/dev/urandom of=$W/s bs=2048 count=1 2>/dev/null; }
BM=$(md5sum < $W/b | cut -c1-32)
ck() { checkfs $1 $M 2>&1 | tr "\r" "\n" | grep -a "not allocated\|already set\|could be freed\|rror\|failed"; echo "checkfs$1 exit ${PIPESTATUS:-?}"; }
r=1
while [ $r -le $R ]; do
	echo "== round $r (stray $STRAY)"
	rm -f $I; dd if=/dev/zero of=$I bs=1M count=64 2>/dev/null
	D=$(diskimage register $I 2>&1 | grep -o "/dev/disk/[^ ']*raw" | head -1)
	[ -n "$D" ] || { echo "REGISTER FAILED"; exit 1; }
	mkfs -t bfs -q -o "block_size 2048" $D kt > /dev/null 2>&1 || { echo "MKFS FAILED"; diskimage unregister $I; exit 1; }
	[ "$STRAY" = yes ] && printf '\200' | dd of=$D bs=1 seek=$((2048 + 2047)) conv=notrunc 2>/dev/null
	mount -t bfs $D $M || { echo "MOUNT FAILED"; diskimage unregister $I; exit 1; }
	i=1; while [ $i -le 300 ]; do cp $W/s $M/s$i; i=$((i+1)); done
	cp $W/a $M/a; sync
	i=1; while [ $i -le 300 ]; do rm $M/s$i; i=$((i+2)); done
	sync; sync
	# no pause from here on: a's free must still be pending
	rm $M/a; checkfs $M > $W/repair.txt 2>&1; rc=$?; cp $W/b $M/b
	echo "repair checkfs exit $rc: $(tr '\r' '\n' < $W/repair.txt | grep -a 'not allocated\|already set\|could be freed' | tr -s '\t ' ' ' | tr '\n' '|')"
	sync
	ck " -c" | tr -s '\t ' ' ' | tr '\n' '|'; echo
	echo "b: $([ "$(md5sum < $M/b | cut -c1-32)" = $BM ] && echo intact || echo DAMAGED)"
	unmount $M; echo "unmount rc $?"
	diskimage unregister $I > /dev/null 2>&1; echo "unregister rc $?"
	r=$((r+1))
done
rm -f $I
echo "syslog bfs/panic since boot: $(grep -ac 'PANIC\|ASSERT' /var/log/syslog) panic/assert lines"
echo KT-END
