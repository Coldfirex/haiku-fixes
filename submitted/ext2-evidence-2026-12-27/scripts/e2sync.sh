#!/bin/sh
# e2sync.sh <label>: changes right after a sync must be on disk after the next sync or unmount. Images in /boot/home/e2 only.
L=$1; D=/boot/home/e2; M=$D/mnt; mkdir -p $D $M; OK=0; WRONG=0
res() { [ "$2" = "$3" ] && { rv=CORRECT; OK=$((OK+1)); } || { rv=WRONG; WRONG=$((WRONG+1)); }; echo "RESULT $L $1: got $2, expected $3: $rv"; }
um() { for i in 1 2 3 4 5 6; do unmount $M && return 0; sleep 1; done; return 1; }
mk() { perl -e 'my ($d, $n) = @ARGV; mkdir($d) or die "mkdir $!"; for (1..$n) { open(F, ">", "$d/$_") or die "open $!"; print F "data $d $_\n"; close(F) }' $1 $2 || echo WRITING FAILED; }
ct() { perl -e 'my ($d, $n) = @ARGV; my $c = 0; for (1..$n) { open(F, "<", "$d/$_") or next; my $x = <F>; $c++ if defined($x) && $x eq "data $d $_\n"; close(F) } print $c' $1 $2; }
(cd $D && tar xzf ~/jr/e2img.tgz) || exit 1
for t in ext4 ext2; do echo "--- $t second sync"; cp $D/$t.img $D/img; mount -t ext2 $D/img $M || { echo MOUNT FAILED; exit 1; }
	mk $M/a 100; sync; mk $M/b 100; sync; cp $D/img $D/img2; sleep 10; um || { echo UNMOUNT FAILED; exit 1; }
	mount -t ext2 $D/img2 $M && { res "$t copy after the 2nd sync, first files" $(ct $M/a 100) 100; res "$t copy after the 2nd sync, second files" $(ct $M/b 100) 100; sleep 5; um; }
	echo "--- $t many syncs"; mount -t ext2 $D/img $M || { echo MOUNT FAILED; exit 1; }; i=0; while [ $i -lt 60 ]; do i=$((i+1)); mk $M/s$i 40; sync; done; sleep 5; um || { echo UNMOUNT FAILED; exit 1; }
	mount -t ext2 $D/img $M && { n=0; for i in $(seq 1 60); do n=$((n+$(ct $M/s$i 40))); done; res "$t files after 60 syncs and remount" $n 2400; sleep 5; um; gzip -1 -c $D/img > ~/jr/e2after-sync-$t.gz; }
done
for t in ext2 ext4; do echo "--- $t unmount after a sync"; sync; sleep 3; cp $D/$t.img $D/img; mount -t ext2 $D/img $M || { echo MOUNT FAILED; exit 1; }
	mk $M/a 100; sync; mk $M/b 100; um || { echo UNMOUNT FAILED; exit 1; }
	mount -t ext2 $D/img $M && { res "$t after unmount, first files" $(ct $M/a 100) 100; res "$t after unmount, second files" $(ct $M/b 100) 100; sleep 5; um; gzip -1 -c $D/img > ~/jr/e2after-um-$t.gz; }
done; rm -f $D/img $D/img2; echo "SUMMARY $L: correct $OK, wrong $WRONG"; echo CKU2-END
