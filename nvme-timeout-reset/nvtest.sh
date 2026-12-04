#!/bin/sh
# nvtest.sh <label> <nvme_stall argument> <limit s> [write|read]: on VM 108, format the QEMU NVMe
# scratch disk, copy 256 MB of random data to it (or read it back), enter KDL to make the test
# driver ignore completions, and report whether the I/O completes, the driver messages, and the md5.
L=$1; ST=$2; LIM=$3; MODE=${4:-write}
N=$HOME/t15585/nvt; D=/dev/disk/nvme/0/raw; M=/nvt
cat /var/log/syslog.1 /var/log/syslog 2>/dev/null | grep -a -q 'QEMU NVMe Ctrl (nvmtest01)' || { echo "$L: QEMU scratch NVMe not found; stopping"; exit 1; }
[ "$(ls /dev/disk/nvme)" = 0 ] || { echo "$L: unexpected NVMe devices; stopping"; exit 1; }
df | grep -q "/dev/disk/nvme" && unmount $M
mkfs -t bfs -q $D nvtest > /dev/null 2>&1; mkdir -p $M; mount -t bfs $D $M || { echo "$L: format/mount failed"; exit 1; }
[ -s $N/src.bin ] || dd if=/dev/urandom of=$N/src.bin bs=1048576 count=256 2>/dev/null
SUM=$(md5sum < $N/src.bin | cut -c1-32)
if [ "$MODE" = read ]; then cp $N/src.bin $M/f && sync && unmount $M && mount -t bfs $D $M || { echo "$L: read setup failed"; exit 1; }; fi
SL=$(wc -l < /var/log/syslog); rm -f $N/done $N/rsum
$N/kdlcmd "nvme_stall $ST"
s=$(date +%s)
if [ "$MODE" = write ]; then ( dd if=$N/src.bin of=$M/f bs=1048576 2>/dev/null; sync; echo ok > $N/done ) &
else ( md5sum < $M/f | cut -c1-32 > $N/rsum; echo ok > $N/done ) & fi
while [ ! -f $N/done ] && [ $(( $(date +%s) - s )) -lt $LIM ]; do sleep 1; done
if [ -f $N/done ]; then echo "$L: $MODE completed in $(( $(date +%s) - s )) s"
else
	echo "$L: $MODE NOT DONE after $LIM s: hung; ending the stall (nvme_stall 0)"
	$N/kdlcmd "nvme_stall 0"
	while [ ! -f $N/done ] && [ $(( $(date +%s) - s )) -lt $((LIM + 120)) ]; do sleep 1; done
	[ -f $N/done ] && echo "$L: completed $(( $(date +%s) - s )) s after the start, once the stall was ended" || { echo "$L: still hung after ending the stall"; exit 2; }
fi
$N/kdlcmd "nvme_stall 0"
tail -n +$((SL + 1)) /var/log/syslog | grep -a "nvme" | sed 's/^KERN: //; s/LBA [0-9]*/LBA n/; s/ of [0-9]* blocks/ of n blocks/' | sort | uniq -c | sed "s/^/$L:   /"
if [ "$MODE" = write ]; then unmount $M; mount -t bfs $D $M; R=$(md5sum < $M/f | cut -c1-32); else R=$(cat $N/rsum); fi
[ "$R" = "$SUM" ] && echo "$L: data OK (md5 matches)" || echo "$L: DATA MISMATCH ($R vs $SUM)"
unmount $M
