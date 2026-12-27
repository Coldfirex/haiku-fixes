#!/bin/sh
# e2rm.sh <label>: removes and shortens a file with a hole that was made by e2fsprogs. Images in /boot/home/e2 only.
L=$1; D=/boot/home/e2; M=$D/mnt; mkdir -p $D $M; OK=0; WRONG=0
res() { [ "$2" = "$3" ] && { rv=CORRECT; OK=$((OK+1)); } || { rv=WRONG; WRONG=$((WRONG+1)); }; echo "RESULT $L $1: got $2, expected $3: $rv"; }
um() { for um_i in 1 2 3 4 5 6; do unmount $M && return 0; sleep 1; done; return 1; }
(cd $D && tar xzf ~/jr/hole.tgz) || exit 1; cp $D/hole.img $D/h2.img
echo "--- shorten"; mount -t ext2 $D/h2.img $M || { echo MOUNT FAILED; exit 1; }
perl -e 'truncate($ARGV[0], 40960) or print "truncate: $!\n"' $M/s & p=$!; i=0; while kill -0 $p 2>/dev/null && [ $i -lt 30 ]; do sleep 1; i=$((i+1)); done; kill -0 $p 2>/dev/null && r=no || r=yes; res "shortened within 30 s" $r yes; [ $r = no ] && { echo CKU2-END; exit; }
res "size and blocks" "$(stat -c '%s %b' $M/s)" "40960 0"; um || { echo UNMOUNT FAILED; exit 1; }; gzip -1 -c $D/h2.img > ~/jr/e2after-rm1.gz
echo "--- remove"; mount -t ext2 $D/hole.img $M || { echo MOUNT FAILED; exit 1; }
rm $M/s & p=$!; i=0; while kill -0 $p 2>/dev/null && [ $i -lt 30 ]; do sleep 1; i=$((i+1)); done; kill -0 $p 2>/dev/null && r=no || r=yes; res "removed within 30 s" $r yes; [ $r = no ] && { echo CKU2-END; exit; }
um || { echo UNMOUNT FAILED; exit 1; }; gzip -1 -c $D/hole.img > ~/jr/e2after-rm2.gz; rm -f $D/h*.img; echo "SUMMARY $L: correct $OK, wrong $WRONG"; echo CKU2-END
