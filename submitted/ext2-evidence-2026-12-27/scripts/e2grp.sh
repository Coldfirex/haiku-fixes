#!/bin/sh
# e2grp.sh <label>: 1 KB blocks, groups of 8192 blocks: a 45 MB file has extents over several whole groups; it is removed again. Images in /boot/home/e2 only.
L=$1; D=/boot/home/e2; M=$D/mnt; mkdir -p $D $M; OK=0; WRONG=0
res() { [ "$2" = "$3" ] && { rv=CORRECT; OK=$((OK+1)); } || { rv=WRONG; WRONG=$((WRONG+1)); }; echo "RESULT $L $1: got $2, expected $3: $rv"; }
um() { for um_i in 1 2 3 4 5 6; do unmount $M && return 0; sleep 1; done; return 1; }
fr() { df $M | tail -n 1 | sed 's/  */ /g'; }
(cd $D && tar xzf ~/jr/grp.tgz) || exit 1; echo "--- groups"; mount -t ext2 $D/grp.img $M || { echo MOUNT FAILED; exit 1; }; b=$(stat -f -c %f $M 2>/dev/null)
perl -e 'open(F, ">", $ARGV[0]) or die; truncate(F, 45*1048576) or die; for (1..45) { syswrite(F, chr(64 + $_) x 1048576) == 1048576 or die "write: $!" } close(F)' $M/big || echo WRITING FAILED; sleep 5; um || { echo UNMOUNT FAILED; exit 1; }; gzip -1 -c $D/grp.img > ~/jr/e2after-grp1.gz
mount -t ext2 $D/grp.img $M || { echo MOUNT FAILED; exit 1; }; res "right MBs" "$(perl -e 'open(F, "<", $ARGV[0]); my $n = 0; for (1..45) { my $x; sysread(F, $x, 1048576); $n++ if $x eq chr(64 + $_) x 1048576 } print $n' $M/big)" 45
rm $M/big; sleep 5; um || { echo UNMOUNT FAILED; exit 1; }; gzip -1 -c $D/grp.img > ~/jr/e2after-grp2.gz
mount -t ext2 $D/grp.img $M && { touch $M/new && r=yes || r=no; }; res "writable after the next mount" $r yes; res "free blocks" "$(stat -f -c %f $M)" "$b"; um; rm -f $D/grp.img; 
echo "--- extent that ends with a group"; mount -t ext2 $D/grpl.img $M || { echo MOUNT FAILED; exit 1; }; b=$(stat -f -c %f $M); rm $M/big; sleep 5; um || { echo UNMOUNT FAILED; exit 1; }; gzip -1 -c $D/grpl.img > ~/jr/e2after-grpl.gz
mount -t ext2 $D/grpl.img $M && { touch $M/new && r=yes || r=no; }; res "writable after removing the Linux file" $r yes; res "free blocks after it" "$(stat -f -c %f $M)" $((b + 20192)); um; rm -f $D/grpl.img
echo "SUMMARY $L: correct $OK, wrong $WRONG"; echo CKU2-END
