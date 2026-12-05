#!/bin/sh
# nvtrim.sh: fill most of the QEMU NVMe scratch volume, delete it, time fstrim; no reset expected.
N=$HOME/t15585/nvt; D=/dev/disk/nvme/0/raw; M=/nvt
df | grep -q "/dev/disk/nvme" && unmount $M
mkfs -t bfs -q $D nvtest > /dev/null 2>&1; mkdir -p $M; mount -t bfs $D $M || exit 1
i=0; while dd if=$N/src.bin of=$M/f$i bs=1048576 2>/dev/null; do i=$((i + 1)); [ $i -ge 64 ] && break; done
sync; echo "trim: filled with $i files"; rm -f $M/f*; sync
SL=$(wc -l < /var/log/syslog); s=$(date +%s)
which fstrim > /dev/null || { echo "trim: no fstrim command"; exit 0; }
echo yes | fstrim $M > $N/trim.txt 2>&1; r=$?; e=$(( $(date +%s) - s ))
echo "trim: fstrim exit $r in $e s ($(tail -1 $N/trim.txt)), resets $(tail -n +$((SL + 1)) /var/log/syslog | grep -a -c "command timed out, resetting")"
unmount $M
