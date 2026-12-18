#!/bin/sh
# runs on VM 109: BFS data test on a virtio-scsi disk. $1 = device dir like /dev/disk/scsi/0/0/1
D=$1/raw; M=/mnt/sd$(echo $1 | tr -dc 0-9)
[ -e $D ] || { echo "NO DISK $D"; exit 1; }
df | grep -q "$1" && { echo REFUSED: mounted; exit 1; }
[ "$(dd if=$D bs=1048576 skip=1023 count=1 2>/dev/null | wc -c)" -eq 1048576 ] && [ "$(dd if=$D bs=1048576 skip=1024 count=1 2>/dev/null | wc -c)" -eq 0 ] || { echo "REFUSED: not a 1 GiB disk"; exit 1; }
echo "read ok, 1 GiB"
mkfs -t bfs -q $D sd >/dev/null 2>&1 || { echo "mkfs FAILED"; exit 1; }
mkdir -p $M && mount -t bfs $D $M || { echo "mount FAILED"; exit 1; }
df $M | grep -q "Device: $D$" || { echo "NOT MOUNTED"; exit 1; }
cd $M || exit 1
dd if=/dev/urandom of=big bs=1048576 count=300 2>/dev/null || { echo "write FAILED"; exit 1; }
mkdir small; i=0; while [ $i -lt 2000 ]; do head -c $((i * 37 % 9000 + 1)) /dev/urandom > small/f$i || { echo "small write FAILED"; exit 1; }; i=$((i+1)); done; sync
A=$(find . -type f | sort | xargs md5sum | md5sum | cut -c1-32); echo "files $(find . -type f | wc -l), sum $A"
cd /; unmount $M || { echo "unmount FAILED"; exit 1; }
mount -t bfs $D $M || { echo "remount FAILED"; exit 1; }
B=$(cd $M && find . -type f | sort | xargs md5sum | md5sum | cut -c1-32); echo "after remount sum $B"; [ "$A" = "$B" ] && echo SUMS-MATCH || echo SUMS-DIFFER
checkfs -c $M 2>&1 | tr '\r' '\n' | grep -v '^ *$'; echo "checkfs rc=$?"
unmount $M; echo "unmount rc=$?"
