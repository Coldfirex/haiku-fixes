#!/bin/sh
# e2ino.sh <label>: 5000 files, so that inodes of three block groups are used (2048 each), then half of them removed. Images in /boot/home/e2 only.
L=$1; D=/boot/home/e2; M=$D/mnt; mkdir -p $D $M; OK=0; WRONG=0
res() { [ "$2" = "$3" ] && { rv=CORRECT; OK=$((OK+1)); } || { rv=WRONG; WRONG=$((WRONG+1)); }; echo "RESULT $L $1: got $2, expected $3: $rv"; }
um() { for um_i in 1 2 3 4 5 6; do unmount $M && return 0; sleep 1; done; return 1; }
count() { perl -e 'my ($m, $a) = @ARGV; my $ok = 0; for my $i ($a..100) { for my $k (1..50) { open(F, "<", "$m/n$i/$k") or next; my $s = <F>; $ok++ if defined($s) && $s eq "data $i $k\n"; close(F) } } print $ok' $M $1; }
(cd $D && tar xzf ~/jr/uninit.tgz) || exit 1; echo "--- inodes"; cp $D/ua.img $D/img; mount -t ext2 $D/img $M || { echo MOUNT FAILED; exit 1; }
perl -e 'my $m = shift; for my $i (1..100) { mkdir("$m/n$i") or die "mkdir: $!"; for (1..50) { open(F, ">", "$m/n$i/$_") or die "write: $!"; print F "data $i $_\n"; close(F) } }' $M || echo WRITING FAILED
sleep 5; um || { echo UNMOUNT FAILED; exit 1; }; gzip -1 -c $D/img > ~/jr/e2after-ino1.gz; mount -t ext2 $D/img $M || { echo MOUNT FAILED; exit 1; }; res "files after remount" "$(count 1)" 5000
perl -e 'my $m = shift; for my $i (1..50) { for (1..50) { unlink("$m/n$i/$_") or die "unlink: $!" } rmdir("$m/n$i") or die "rmdir: $!" }' $M || echo REMOVING FAILED
sleep 5; um; mount -t ext2 $D/img $M || { echo MOUNT FAILED; exit 1; }; res "files left" "$(count 51)" 2500; um; gzip -1 -c $D/img > ~/jr/e2after-ino2.gz; rm -f $D/img; echo "SUMMARY $L: correct $OK, wrong $WRONG"; echo CKU2-END
