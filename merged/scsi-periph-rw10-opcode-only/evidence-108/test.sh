#!/bin/sh
# runs on the VM: rw10 test on a 3 GiB SCSI disk. usage: rw10test.sh <raw device> stock|fix
D=$1; MODE=$2; M=/mnt/rw10
[ -n "$D" ] && [ -e "$D" ] || { echo "NO DEVICE $D"; exit 1; }
case "$D" in */scsi/*/raw) ;; *) echo "REFUSED $D: not a SCSI raw device"; exit 1;; esac
df | grep -q "${D%/raw}" && { echo "REFUSED $D: mounted"; exit 1; }
rd() { dd if=$D of=/dev/null bs=1048576 skip=$1 count=1 2>&1 | grep "copied"; }
echo "device $D, mode $MODE, $(uname -v)"
echo "scsi_periph md5 $(md5sum < /boot/system/add-ons/kernel/generic/scsi_periph | cut -c1-32)"
echo "1) read at 2000 MiB: $(rd 2000)"
echo "2) read past the end: $(rd 3072)"
echo "3) read at 2000 MiB again: $(rd 2000)"
echo "3b) read at 1100 MiB: $(rd 1100)"
[ "$MODE" = fix ] || { echo RW10TEST-DONE; exit 0; }
mkfs -t bfs -q $D rw10 >/dev/null 2>&1 || { echo "mkfs FAILED"; exit 1; }; mkdir -p $M && mount -t bfs $D $M || { echo "MOUNT FAILED"; exit 1; }
df $M | grep -q "Device: $D$" || { echo "WRONG MOUNT"; exit 1; }
dd if=$D of=/dev/null bs=1048576 skip=3072 count=1 2>/dev/null
mkdir $M/d1 && echo "4) mkdir after a past-end read: ok" || echo "4) mkdir FAILED"
dd if=/dev/urandom of=$M/big bs=1048576 count=2500 2>&1 | grep copied; a=$(md5sum < $M/big)
unmount $M; mount -t bfs $D $M || { echo "REMOUNT FAILED"; exit 1; }; b=$(md5sum < $M/big)
[ "$a" = "$b" ] && echo "5) 2.5 GiB file same after remount" || echo "5) FILE DIFFERS"
checkfs -c $M 2>&1; echo "checkfs rc=$?"; unmount $M; echo "unmount rc=$?"
echo RW10TEST-DONE
