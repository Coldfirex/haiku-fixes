#!/bin/bash
# enospc-mkfifo.sh <image> <rounds>: enospc-attr.sh plus FIFOs (review on
# #1656). On a test VM, fill a small BFS image, then
# create files with attributes until ENOSPC, so that Inode::Create() and
# WriteAttribute() fail after InodeAllocator::Keep() and abort the
# transaction (bfs-new-inode-abort). Every fifth create is a FIFO, which goes
# through bfs_create_special_node(). Checks for panics and runs checkfs -c.
IMG=${1:-/boot/home/enospc/e.img}; R=${2:-20}; M=/enospc; L=~/enospc-mkfifo.log
exec > $L 2>&1
echo "kernel $(md5sum /boot/system/kernel_x86* 2>/dev/null | cut -c1-8 | tr '\n' ' ')"
echo "bfs $(md5sum /boot/system/add-ons/kernel/file_systems/bfs | cut -c1-8)"
p0=$(grep -ciE 'PANIC|transaction.*aborted' /var/log/syslog)
mkdir -p $(dirname $IMG) $M
for r in $(seq 1 $R); do
	dd if=/dev/zero of=$IMG bs=1M count=8 2>/dev/null
	mkfs -t bfs -q -o "block_size 1024" $IMG enospc || { echo "mkfs failed"; break; }
	mount -t bfs $IMG $M || { echo "mount failed"; break; }
	# fill the data area, leaving a little room that the loop below uses up
	dd if=/dev/zero of=$M/fill bs=1k count=$((7000 + r * 13)) 2>/dev/null
	n=0 fail=0
	for i in $(seq 1 400); do
		f=$M/f$i
		# long symlinks, small and large attributes: each needs new blocks
		if [ $((i % 5)) = 1 ]; then
			mkfifo $f 2>/dev/null || fail=$((fail+1))
		elif [ $((i % 3)) = 0 ]; then
			ln -s "$(head -c 900 /dev/zero | tr '\0' x)" $f 2>/dev/null || fail=$((fail+1))
		else
			touch $f 2>/dev/null || { fail=$((fail+1)); continue; }
			addattr -t string small "$(head -c $((i % 200 + 10)) /dev/zero | tr '\0' a)" $f 2>/dev/null
			addattr -t string big "$(head -c $((i * 37 % 3000 + 500)) /dev/zero | tr '\0' b)" $f 2>/dev/null \
				|| fail=$((fail+1))
		fi
		n=$((n+1))
	done
	ls $M > /dev/null; listattr $M/f1 > /dev/null 2>&1
	rm -f $M/f* ; sync
	c=$(checkfs -c $M 2>&1); cs=$?
	unmount $M || { echo "round $r: unmount failed"; break; }
	diskimage unregister $IMG > /dev/null 2>&1
	echo "round $r: made $n, failed $fail, checkfs exit $cs"
	echo "$c" | grep -vE '^\s*$' | sed 's/^/   /'
done
echo "panics/aborts in syslog: $(( $(grep -ciE 'PANIC|transaction.*aborted' /var/log/syslog) - p0 ))"
rm -f $IMG
echo ENOSPC-END
