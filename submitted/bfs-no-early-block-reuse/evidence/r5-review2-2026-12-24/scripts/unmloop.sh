#!/bin/bash
# unmloop.sh <image> <iterations> [mountpoint]: #1718 review (12akakor):
# unmount right when the log flusher writes the idle transaction. Each
# iteration mounts a BFS image, runs checkfs -c (shows the last unmount
# left a clean volume), writes a new file and removes the previous one (so
# the log entry also frees blocks) and a new directory of 60 entries,
# waits D seconds (1.6 .. 4.5 s in 0.1 s
# steps, around the block cache's ~2 s idle event), then unmounts. An
# unmount that has not returned after 60 s is a hang: thread list saved,
# script stops (the volume can't be used any more). "busy" is retried
# once a second up to 10 times (virtio-blk unmounts can be busy at first).
IMG=${1:-/boot/home/unm/u.img}; N=${2:-60}; M=${3:-/unm}; L=~/unmloop.log
exec > $L 2>&1
echo "kernel $(md5sum /boot/system/kernel_x86* 2>/dev/null | cut -c1-8 | tr '\n' ' ')"
echo "bfs $(md5sum /boot/system/add-ons/kernel/file_systems/bfs | cut -c1-8)"
p0=$(grep -ciE 'PANIC|ASSERT' /var/log/syslog)
mkdir -p $(dirname $IMG) $M
dd if=/dev/zero of=$IMG bs=1M count=64 2>/dev/null
mkfs -t bfs -q -o "block_size 1024" $IMG unm || { echo "mkfs failed"; exit 1; }
hangs=0 busy=0 bad=0 done=0
for i in $(seq 1 $N); do
	mount -t bfs $IMG $M || { echo "iter $i: mount failed"; bad=$((bad+1)); break; }
	c=$(checkfs -c $M 2>&1); cs=$?
	echo "iter $i checkfs exit $cs: $(echo "$c" | tr '\n' ' ' | tr -s ' ')"
	[ $(echo "$c" | grep -cE "^[[:space:]]*0 blocks (not allocated|already set|could be freed)") = 3 ] || bad=$((bad+1))
	[ $cs = 0 ] || bad=$((bad+1))
	# the change: a new data file, the previous one removed, a few names
	dd if=/dev/urandom of=$M/d$i bs=1k count=$((200 + i % 7 * 50)) 2>/dev/null
	rm -f $M/d$((i - 1))
	for k in 1 2 3 4 5; do touch $M/n$i.$k; done
	rm -f $M/n$((i - 1)).*
	# a new directory with enough entries to grow its B+tree: its
	# preallocated blocks are trimmed by put_vnode() during the unmount,
	# after the VFS sync, which gives the log flusher a new transaction
	mkdir $M/dir$i
	for k in $(seq 1 60); do touch $M/dir$i/entry-with-a-long-name-$k; done
	rm -rf $M/dir$((i - 1))
	D=$(( 16 + (i - 1) % 30 ))
	sleep $((D / 10)).$((D % 10))
	t0=$(date +%s)
	for try in $(seq 1 10); do
		unmount $M > /tmp/unm.err 2>&1 &
		up=$!
		w=0
		while kill -0 $up 2>/dev/null && [ $w -lt 600 ]; do sleep 0.1; w=$((w+1)); done
		if kill -0 $up 2>/dev/null; then
			echo "iter $i (D=$((D / 10)).$((D % 10)) s): HANG: unmount did not return in 60 s"
			hangs=1
			ps -a > ~/unmloop-hang-threads.txt 2>&1
			grep -iE "bfs|unmount|flusher" ~/unmloop-hang-threads.txt
			break 2
		fi
		wait $up; rc=$?
		[ $rc = 0 ] && break
		grep -qi busy /tmp/unm.err && busy=$((busy+1))
		echo "iter $i try $try: unmount rc $rc: $(cat /tmp/unm.err)"
		sleep 1
	done
	[ $rc = 0 ] || { echo "iter $i: unmount failed 10 times"; bad=$((bad+1)); break; }
	echo "iter $i D=$((D / 10)).$((D % 10)) s: unmount ok in $(( $(date +%s) - t0 )) s; superblock flags/log_start/log_end: $(od -An -tx4 -j 596 -N4 $IMG | tr -d ' ') $(od -An -td8 -j 608 -N8 $IMG | tr -d ' ') $(od -An -td8 -j 616 -N8 $IMG | tr -d ' ')"
	done=$i
done
if [ $hangs = 0 ] && [ $bad = 0 ]; then
	mount -t bfs $IMG $M && { c=$(checkfs -c $M 2>&1); cs=$?; echo "final checkfs exit $cs: $(echo "$c" | tr '\n' ' ' | tr -s ' ')"; [ $cs = 0 ] || bad=$((bad+1)); unmount $M; }
fi
p1=$(grep -ciE 'PANIC|ASSERT' /var/log/syslog)
echo "RESULT: iterations $done/$N, hangs $hangs, busy retries $busy, bad $bad, new syslog panic/assert lines $((p1 - p0))"
