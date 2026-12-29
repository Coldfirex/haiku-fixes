#!/bin/bash
# comp-run.sh <label> <MB free>: compressed files, first with enough memory, then with little
W=/boot/home/ub; M=$W/mc; I=$W/comp.img; mkdir -p $M; cd $W; exec > $W/comp-$1.log 2>&1 < /dev/null
CC=gcc; [ "$(gcc -dumpversion | cut -c1)" = 2 ] && CC=gcc-x86; $CC -Wall -O2 -o comp comp.c || { echo "COMP-END build failed"; exit 1; }
mounted() { [ "$(stat -c %d $M)" != "$(stat -c %d $W)" ]; }
for keep in 0 $2; do
echo "== memory left free: $keep (0 = plenty)"
dd if=/dev/zero of=$I bs=1M count=200 2>/dev/null; D=$(diskimage register $I 2>&1 | grep -oE '/dev/disk/[^ "]*' | head -1)
for k in 1 2 3; do mkfs -q -t ntfs "$D" comp > /dev/null 2>&1 && break; sleep 3; done
sync; ./comp flag "$D" || { echo "COMP-END flag failed"; exit 1; }
mount -t ntfs "$D" $M && mounted || { echo "COMP-END mount failed"; exit 1; }
[ $keep = 0 ] && md5sum < $(listimage | grep -oE '/boot/.*file_systems/ntfs' | head -1) | cut -c1-8
./comp write $M $keep; cd $W; unmount $M; mounted && { echo "COMP-END unmount failed"; exit 1; }
mount -t ntfs "$D" $M && mounted || { echo "COMP-END mount 2 failed"; exit 1; }
./comp check $M; unmount $M; diskimage unregister "$D"; rm -f $I
done
echo "COMP-END done"
