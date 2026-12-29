#!/bin/bash
# sq-run.sh <label> <MB free>: squashfs image with a 4 GiB file, then reads with little memory
W=/boot/home/ub; M=$W/msq; I=$W/sq.img; mkdir -p $M $W/sqsrc; cd $W; exec > $W/sq-$1.log 2>&1 < /dev/null
CC=gcc; [ "$(gcc -dumpversion | cut -c1)" = 2 ] && CC=gcc-x86; $CC -Wall -O2 -o sqio sqio.c || { echo "SQ-END build failed"; exit 1; }
mounted() { [ "$(stat -c %d $M)" != "$(stat -c %d $W)" ]; }
[ -f $I ] || { ./sqio pat 8389842 > sqsrc/data; cp sqsrc/data sqsrc/data2; dd if=/dev/zero of=sqsrc/zero bs=1M count=2 2>/dev/null
mksquashfs sqsrc $I -quiet -no-progress -comp gzip -p "big f 644 0 0 cd $W; ./sqio pat 1048576; dd if=/dev/zero bs=1M count=4095 2>/dev/null; ./sqio pat 100" || { echo "SQ-END mksquashfs failed"; exit 1; }; sync; }
ls -l $I; D=$(diskimage register $I 2>&1 | grep -oE '/dev/disk/[^ "]*' | head -1); mount -t squashfs -o ro "$D" $M && mounted || { echo "SQ-END mount failed"; exit 1; }
F=$(listimage 1 | grep -oE '/boot/[^ ]*file_systems/squashfs' | head -1); echo "$F $(md5sum < $F | cut -c1-8)"
./sqio big $M; cd $W; unmount $M; mount -t squashfs -o ro "$D" $M && mounted || { echo "SQ-END mount 2 failed"; exit 1; }
sync; ./sqio low $M $2; cd $W; for k in 1 2 3 4 5; do unmount $M && break; sleep 1; done; diskimage unregister "$D"; echo "SQ-END done"
