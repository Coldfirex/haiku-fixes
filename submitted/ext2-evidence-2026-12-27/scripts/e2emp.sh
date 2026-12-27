#!/bin/sh
# e2emp.sh <label>: directories whose blocks get empty; e2fsck of the image shows the result. Images in /boot/home/e2 only.
L=$1; D=/boot/home/e2; M=$D/mnt; I=$D/img; mkdir -p $D $M $I; OK=0; WRONG=0
res() { [ "$2" = "$3" ] && { rv=CORRECT; OK=$((OK+1)); } || { rv=WRONG; WRONG=$((WRONG+1)); }; echo "RESULT $L $1: got $2, expected $3: $rv"; }
um() { for um_i in 1 2 3 4 5 6; do unmount $M && return 0; sleep 1; done; return 1; }
(cd $D && tar xzf ~/jr/hole.tgz) || exit 1; echo "--- emptied directories"; mount -t ext2 $D/hole.img $M || { echo MOUNT FAILED; exit 1; }
mkdir $M/one $M/all $M/most; touch $M/one/x; rm $M/one/x
perl -e 'my $m = shift; for my $d ("all", "most") { for (1..600) { open(F, ">", "$m/$d/a_longer_file_name_$_") or die "$!"; close F } unlink("$m/$d/a_longer_file_name_$_") for ($d eq "all" ? (1..600) : (1..590)) }' $M || echo WRITING FAILED
sync; sleep 2; um || { echo UNMOUNT FAILED; exit 1; }; gzip -1 -c $D/hole.img > ~/jr/e2after-emp1.gz; mount -t ext2 $D/hole.img $M || { echo MOUNT FAILED; exit 1; }
res "files left in all" "$(ls $M/all | wc -l | tr -d ' ')" 0; res "files left in most" "$(ls $M/most | wc -l | tr -d ' ')" 10
touch $M/all/new; res "remove the empty directory after that" "$(rm $M/all/new && rmdir $M/all && echo yes || echo no)" yes
um; gzip -1 -c $D/hole.img > ~/jr/e2after-emp2.gz; rm -f $D/hole.img; echo "SUMMARY $L: correct $OK, wrong $WRONG"; echo CKU2-END
