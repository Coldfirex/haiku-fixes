#!/bin/sh
# e2ln.sh <label>: names after one with 255 bytes in an ext4 directory. Images in /boot/home/e2 only.
L=$1; D=/boot/home/e2; M=$D/mnt; mkdir -p $D $M; OK=0; WRONG=0
res() { [ "$2" = "$3" ] && { rv=CORRECT; OK=$((OK+1)); } || { rv=WRONG; WRONG=$((WRONG+1)); }; echo "RESULT $L $1: got $2, expected $3: $rv"; }
um() { for um_i in 1 2 3 4 5 6; do unmount $M && return 0; sleep 1; done; return 1; }
(cd $D && tar xzf ~/jr/eqh.tgz) || exit 1; N=$(perl -e 'print "x" x 255')
echo "--- names after one with 255 bytes"; mount -t ext2 $D/eq1.img $M || { echo MOUNT FAILED; exit 1; }
mkdir $M/l; res "create the long name" "$(echo long > $M/l/$N && echo yes || echo no)" yes; res "create a name after it" "$(echo one > $M/l/one && echo yes || echo no)" yes
um || { echo UNMOUNT FAILED; exit 1; }; mount -t ext2 $D/eq1.img $M || { echo MOUNT FAILED; exit 1; }
res "read the long name after remount" "$(cat $M/l/$N 2>/dev/null)" long; res "read the name after it" "$(cat $M/l/one 2>/dev/null)" one
res "create it again without O_EXCL, entries" "$(echo two > $M/l/one; ls $M/l | wc -l | tr -d ' ')" 2
res "rename it" "$(mv $M/l/one $M/l/two && echo yes || echo no)" yes; res "remove both" "$(rm $M/l/two $M/l/$N && rmdir $M/l && echo yes || echo no)" yes
um; gzip -1 -c $D/eq1.img > ~/jr/e2after-ln.gz; rm -f $D/eq1.img $D/eq2.img; echo "SUMMARY $L: correct $OK, wrong $WRONG"; echo CKU2-END
