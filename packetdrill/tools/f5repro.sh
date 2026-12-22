#!/bin/sh
# F5: close() of a descriptor that was disconnected while in poll().
# Uses VM 108's shared NVMe scratch disk (free to format).
DEV=/dev/disk/nvme/0/raw
MNT=/f5test
[ -e $DEV ] || { echo "no $DEV"; exit 1; }
mkfs -q -t bfs $DEV f5test > /dev/null 2>&1 || mkfs -t bfs $DEV f5test < /dev/null
mkdir -p $MNT && mount -t bfs $DEV $MNT || { echo "mount failed"; exit 1; }
mkfifo $MNT/p && ls -l $MNT/p
sync
# tuntest poll opens the FIFO read/write (does not block) and polls 30 s
~/pd/tuntest poll $MNT/p > /tmp/f5.out 2>&1 &
pid=$!
sleep 2
unmount -f $MNT; echo "forced unmount=$?"
i=0; while kill -0 $pid 2>/dev/null && [ $i -lt 40 ]; do sleep 1; i=$((i+1)); done
cat /tmp/f5.out
