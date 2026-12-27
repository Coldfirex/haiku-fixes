#!/bin/sh
# e2eqh.sh <label>: ext4 directories with two names that have the same hash. Images in /boot/home/e2 only.
L=$1; D=/boot/home/e2; M=$D/mnt; mkdir -p $D $M; OK=0; WRONG=0
res() { [ "$2" = "$3" ] && { rv=CORRECT; OK=$((OK+1)); } || { rv=WRONG; WRONG=$((WRONG+1)); }; echo "RESULT $L $1: got $2, expected $3: $rv"; }
um() { for um_i in 1 2 3 4 5 6; do unmount $M && return 0; sleep 1; done; return 1; }
found() { fn=0; while read f; do [ -f $1/$f ] && fn=$((fn+1)) || echo "not found: $f"; done < $2; echo $fn; }
check() { found $1 $2 > $D/out; grep "not found" $D/out | head -5; res "$3, found by name" "$(tail -n 1 $D/out)" "$4"; res "$3, listed" "$(ls $1 | wc -l | tr -d ' ')" "$4"; }
(cd $D && tar xzf ~/jr/eqh.tgz) || exit 1
echo "--- block split between two names with the same hash"; mount -t ext2 $D/eq1.img $M || { echo MOUNT FAILED; exit 1; }
mkdir $M/d; while read f; do touch $M/d/$f || echo "create failed: $f"; done < $D/names
check $M/d $D/names "254 new files" 254; sync; sleep 1; um || { echo UNMOUNT FAILED; exit 1; }
gzip -1 -c $D/eq1.img > ~/jr/e2after-eq1.gz; mount -t ext2 $D/eq1.img $M || { echo MOUNT FAILED; exit 1; }
check $M/d $D/names "254 new files after remount" 254
(cd $M/d && rm -f $(cat $D/names)); res "remove the directory" "$(rm -f $M/d/* 2>/dev/null; rmdir $M/d && echo yes || echo no)" yes; um
gzip -1 -c $D/eq1.img > ~/jr/e2after-eq2.gz
echo "--- directory made by Linux, same hash in two blocks"; mount -t ext2 $D/eq2.img $M || { echo MOUNT FAILED; exit 1; }
n=$(wc -l < $D/names2 | tr -d ' '); check $M/d $D/names2 "$n files made by Linux" $n; um
rm -f $D/eq1.img $D/eq2.img; echo "SUMMARY $L: correct $OK, wrong $WRONG"; echo CKU2-END
