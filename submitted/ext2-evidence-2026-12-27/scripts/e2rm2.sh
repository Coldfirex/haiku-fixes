#!/bin/sh
# e2rm2.sh: only removes the file with a hole
D=/boot/home/e2; M=$D/mnt; mkdir -p $D $M; (cd $D && tar xzf ~/jr/hole.tgz) || exit 1; echo "--- remove"; mount -t ext2 $D/hole.img $M || { echo MOUNT FAILED; exit 1; }
rm $M/s & p=$!; i=0; while kill -0 $p 2>/dev/null && [ $i -lt 40 ]; do sleep 1; i=$((i+1)); done; kill -0 $p 2>/dev/null && echo "RESULT rm of a file with a hole: still running after 40 s" || echo "RESULT rm finished after $i s"; touch $M/x & q=$!; sleep 8; kill -0 $q 2>/dev/null && echo "RESULT creating another file on the volume: blocked for 8 s" || echo "RESULT another file could be created"; echo CKU2-END
