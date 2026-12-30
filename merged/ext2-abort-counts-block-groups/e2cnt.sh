#!/bin/sh
# e2cnt.sh <label>: a file is resized to more than the free space, which fails after all groups were used. Then the space must be usable, and the counts right. Images in /boot/home/e2 only.
L=$1; D=/boot/home/e2; M=$D/mnt; I=$D/img.cnt; mkdir -p $D $M || exit 1; OK=0; WRONG=0
res() { [ "$2" = "$3" ] && { rv=CORRECT; OK=$((OK+1)); } || { rv=WRONG; WRONG=$((WRONG+1)); }; echo "RESULT $L $1: got $2, expected $3: $rv"; }
um() { for um_i in 1 2 3 4 5 6; do unmount $M && return 0; sleep 1; done; return 1; }
(cd $D && tar xzf ~/jr/uninit.tgz) || exit 1
for t in ua ub uc; do echo "--- $t"; cp $D/$t.img $I; mount -t ext2 $I $M || { echo MOUNT FAILED; exit 1; }; echo start > $M/keep; sync
	for n in 1 2 3; do perl -e 'open(F, ">", $ARGV[0]) or die "open: $!"; print truncate(F, 200*1048576) ? "resized\n" : "refused: $!\n"; close(F); unlink($ARGV[0])' $M/big > $D/o; cat $D/o; done; res "$t resize refused" "$(cut -c1-7 $D/o)" refused
	perl -e 'open(F, ">", $ARGV[0]) or die "open: $!"; for (1..45) { my $w = syswrite(F, chr(64 + $_) x 1048576); defined($w) && $w == 1048576 or die "write $_: $!\n" } close(F) or die' $M/data && w=yes || w=no; res "$t 45 MB written" $w yes
	um || { echo UNMOUNT FAILED; exit 1; }; gzip -1 -c $I > ~/jr/e2after-cnt-$t.gz; mount -t ext2 $I $M || { echo MOUNT FAILED; exit 1; }
	touch $M/new && w=yes || w=no; res "$t writable after the next mount" $w yes
	res "$t right MB" "$(perl -e 'open(F, "<", $ARGV[0]); my ($x, $n) = ("", 0); for (1..45) { sysread(F, $x, 1048576); $n++ if $x eq chr(64 + $_) x 1048576 } print $n' $M/data)" 45; um || { echo UNMOUNT FAILED; exit 1; }; done
rm -f $I; echo "PANIC lines: $(cat /var/log/syslog.1 /var/log/syslog 2>/dev/null | grep -a -c PANIC)"; echo "SUMMARY $L: correct $OK, wrong $WRONG"; echo CKU2-END
