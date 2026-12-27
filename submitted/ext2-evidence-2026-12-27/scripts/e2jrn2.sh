#!/bin/sh
# e2jrn2.sh <label>: ext4 volumes with and without checksums in the journal: several transactions, then a normal unmount. Images in /boot/home/e2 only; e2fsck is run elsewhere.
L=$1; D=/boot/home/e2; M=$D/mnt; mkdir -p $D $M; OK=0; WRONG=0
res() { [ "$2" = "$3" ] && { res_v=CORRECT; OK=$((OK+1)); } || { res_v=WRONG; WRONG=$((WRONG+1)); }; echo "RESULT $L $1: got $2, expected $3: $res_v"; }
um() { for um_i in 1 2 3 4 5 6; do unmount $M && return 0; sleep 1; done; return 1; }
mk() { perl -e 'my ($d, $n) = @ARGV; mkdir($d) or die "mkdir $!"; for (1..$n) { open(F, ">", "$d/$_") or die "open $!"; print F "data $_\n"; close(F) }' $1 $2 || echo WRITING FAILED; }
ct() { perl -e 'my ($d, $n) = @ARGV; my $c = 0; for (1..$n) { open(F, "<", "$d/$_") or next; my $x = <F>; $c++ if defined($x) && $x eq "data $_\n"; close(F) } print $c' $1 $2; }
(cd $D && tar xzf ~/jr/jrn.tgz) || exit 1
for v in j0 j3; do echo "--- $v several transactions"; cp $D/$v.img $D/img; mount -t ext2 $D/img $M || { echo MOUNT FAILED; continue; }
	for t in 1 2 3 4 5; do mk $M/t$t 50; sleep 7; done; um || { echo UNMOUNT FAILED; exit 1; }; gzip -1 -c $D/img > ~/jr/e2after-jrnclean-$v.gz
	mount -t ext2 $D/img $M && r=yes || r=no; res "$v mounts again" $r yes; [ $r = yes ] && { n=0; for t in 1 2 3 4 5; do n=$((n+$(ct $M/t$t 50))); done; res "$v files" $n 250; um; }
done; rm -f $D/img; echo "SUMMARY $L: correct $OK, wrong $WRONG"; echo CKU2-END
