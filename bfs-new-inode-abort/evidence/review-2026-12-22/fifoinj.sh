#!/bin/bash
# fifoinj.sh <rounds>: with a TEST ONLY bfs that fails every third FIFO create
# after Inode::Create() (in place of Transaction::Done()), create FIFOs on a
# fresh image so that the next create reuses the aborted inode's block.
R=${1:-5}; IMG=/boot/home/enospc/fi.img; M=/fifoinj; L=~/fifoinj.log
exec > $L 2>&1
echo "kernel $(md5sum /boot/system/kernel_x86_64 | cut -c1-8) bfs $(md5sum /boot/system/add-ons/kernel/file_systems/bfs | cut -c1-8)"
p0=$(grep -ciE 'PANIC|already exists' /var/log/syslog); i0=$(grep -c 'injected special node' /var/log/syslog)
mkdir -p $(dirname $IMG) $M
for r in $(seq 1 $R); do
	dd if=/dev/zero of=$IMG bs=1M count=8 2>/dev/null
	mkfs -t bfs -q -o "block_size 1024" $IMG fifoinj || { echo "mkfs failed"; break; }
	mount -t bfs $IMG $M || { echo "mount failed"; break; }
	ok=0 fail=0 other=""
	for i in $(seq 1 60); do
		if e=$(mkfifo $M/p$i 2>&1); then ok=$((ok+1)); else fail=$((fail+1)); [ -z "$other" ] && other="$e"; fi
		sync
	done
	n=$(ls $M | grep -c '^p'); sync
	c=$(checkfs -c $M 2>&1); cs=$?
	unmount $M; us=$?
	mount -t bfs $IMG $M && n2=$(ls $M | grep -c '^p') && unmount $M
	diskimage unregister $IMG > /dev/null 2>&1
	echo "round $r: mkfifo ok $ok failed $fail (first: $other), entries $n, after remount $n2, checkfs exit $cs, unmount $us"
	echo "$c" | grep -vE '^\s*$' | sed 's/^/   /'
done
echo "injected: $(( $(grep -c 'injected special node' /var/log/syslog) - i0 )), panics/already exists: $(( $(grep -ciE 'PANIC|already exists' /var/log/syslog) - p0 ))"
rm -f $IMG
echo FIFOINJ-END
