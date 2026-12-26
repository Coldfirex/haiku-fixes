#!/bin/sh
# soak.sh: on the laptop. stress-ng on the Seagate USB disk (fresh whole-disk
# BFS, 2 KiB blocks), unmount + mount + checkfs -c after every run.
D=/dev/disk/usb/0/0/raw; M=/fstest
{ ~/t15585/driveinfo $D 2>&1; ~/t15585/devinfo $D 2>&1; } | grep -q "Seagate BUP Slim BK" || { echo "NOT THE TEST DISK"; exit 1; }
for i in 1 2 3 4 5; do df | grep -q "$D" || break; unmount $M 2>/dev/null; sleep 2; done
df | grep -q "$D" && { echo "CANNOT UNMOUNT"; exit 1; }
mkfs -t bfs -q -o "block_size 2048" $D fstest >/dev/null 2>&1 || { echo "mkfs failed"; exit 1; }
mkdir -p $M; mount -t bfs $D $M || { echo "MOUNT FAILED"; exit 1; }
echo "#### soak $(date +%T) kernel $(md5sum < /boot/system/kernel_x86_64 | cut -c1-8) bfs $(md5sum < /boot/system/add-ons/kernel/file_systems/bfs | cut -c1-8)"
for s in filerace dir rename dentry metamix; do for r in 1 2; do
	mkdir -p $M/w; cd $M/w; stress-ng --$s 2 -t 60 --temp-path $M/w 2>&1 | grep -a "successful\|fail\|unsucc\|skipped" | tail -3; cd /; rm -rf $M/w
	u=0; for t in $(seq 1 20); do unmount $M 2>/dev/null && { u=1; break; }; sleep 3; done
	[ $u = 1 ] || { echo "UNMOUNT BUSY after 60 s"; ps | grep -a "stress\|Tracker\|query" | head -5; exit 1; }
	[ $t -gt 1 ] && echo "unmount needed $t tries"
	mount -t bfs $D $M || { echo "REMOUNT FAILED"; exit 1; }
	checkfs -c $M > /tmp/r4lap-cf.txt 2>&1; rc=$?
	echo "== $s $r: checkfs rc $rc, panics $(grep -c PANIC /var/log/syslog); full output:"; tr '\r' '\n' < /tmp/r4lap-cf.txt | grep -av '^ *$'
done; done
unmount $M; echo "unmount rc $?"; mount -t bfs $D $M; echo "SOAK-END"
