#!/bin/sh
# e2inj.sh <label>: directories are removed and their blocks used again for files, over many small
# transactions; block_cache_discard() writes fail (test only). Uses images in /boot/home/e2 only.
L=$1; D=/boot/home/e2; M=$D/mnt; I=$D/img; mkdir -p $D $M || exit 1; OK=0; WRONG=0; N=100
res() { [ "$2" = "$3" ] && { rv=CORRECT; OK=$((OK+1)); } || { rv=WRONG; WRONG=$((WRONG+1)); }; echo "RESULT $L $1: got $2, expected $3: $rv"; }
um() { for i in 1 2 3 4 5 6; do unmount $M && return 0; sleep 1; done; return 1; }
forced() { sleep 3; cat /var/log/syslog.old /var/log/syslog 2>/dev/null | grep -a -c "TEST: failing"; }
count() { perl -e 'my ($m, $n) = @ARGV; my $ok = 0; for my $i (1..$n) { for my $k (1..40) { open(F, "<", "$m/n$i/$k") or next; my $s = <F>; $ok++ if defined($s) && $s eq "data $i $k\n"; close(F) } } print $ok' $M $N; }
(cd $D && tar xzf ~/jr/uninit.tgz) || exit 1
for t in churn-ext4-1 churn-ext4-2 churn-ext4-3; do echo "--- $t"; b=$(forced)
	cp $D/ua.img $I; mount -t ext2 $I $M || { echo MOUNT FAILED; exit 1; }
	perl -e 'my ($m, $n) = @ARGV; $| = 1; for my $i (1..$n) { print "round $i\n" if $i % 20 == 0; mkdir("$m/d") or die "mkdir: $!";
		for (1..400) { open(F, ">", "$m/d/a_longer_file_name_$_") or die "create: $!"; close(F) } unlink("$m/d/a_longer_file_name_$_") or die "unlink: $!" for (1..400);
		rmdir("$m/d") or die "rmdir: $!"; mkdir("$m/n$i") or die "mkdir n: $!"; for (1..40) { open(F, ">", "$m/n$i/$_") or die "write: $!"; print F "data $i $_\n"; close(F) } }' $M $N || echo "WRITING FAILED"
	res "$t files" "$(count)" $((N*40)); sync; um || { echo UNMOUNT FAILED; exit 1; }; echo "$t: forced errors $(($(forced)-b))"; [ "$(forced)" = 0 ] && { echo "NOTHING FORCED, STOP"; exit 1; }
	mount -t ext2 $I $M || { echo MOUNT FAILED; exit 1; }; res "$t files after remount" "$(count)" $((N*40)); um; gzip -c $I > ~/jr/e2after-$t.gz
done; rm -f $I; echo "small transactions: $(cat /var/log/syslog.old /var/log/syslog 2>/dev/null | grep -a -c "TEST: every transaction")"; echo "forced errors: $(forced)"; echo "SUMMARY $L: correct $OK, wrong $WRONG"; echo CKU2-END
