#!/bin/sh
# e2sk3.sh <label> [seconds]: mount time with 512 block groups, then stress-ng on ext4 and ext3 image files (1 GiB), remounted and compared after every run. Images in /boot/home/e2 only, kept for e2fsck.
L=$1; S=${2:-60}; D=/boot/home/e2; M=$D/mnt; mkdir -p $D $M || exit 1; OK=0; WRONG=0
res() { [ "$2" = "$3" ] && { rv=CORRECT; OK=$((OK+1)); } || { rv=WRONG; WRONG=$((WRONG+1)); }; echo "RESULT $L $1: got $2, expected $3: $rv"; }
um() { for um_i in 1 2 3 4 5 6 7 8 9 10; do unmount $M 2>/dev/null && return 0; sleep 3; done; return 1; }
logs() { cat /var/log/syslog.old /var/log/syslog.1 /var/log/syslog 2>/dev/null; }
gunzip -c ~/jr/grp512.img.gz > $D/grp.img && sync || exit 1
for i in 1 2 3 4 5 6; do echo "mount time $L $i: $(perl -MTime::HiRes=time -e '$t = time; system("mount", "-t", "ext2", @ARGV) == 0 or print "FAILED "; printf "%.1f ms", (time - $t) * 1000' $D/grp.img $M)"; [ $i = 6 ] && { mkdir $M/x && w=yes || w=no; res "512 groups writable" $w yes; }; um || { echo UNMOUNT FAILED; exit 1; }; done; rm -f $D/grp.img
(cd $D && tar xzf ~/jr/soak.tgz) || exit 1
for t in ext4 ext3; do I=$D/soak-$t.img; mount -t ext2 $I $M || { echo MOUNT FAILED; exit 1; }
	mkdir $M/keep; perl -e 'for my $i (1..200) { open(F, ">", "$ARGV[0]/$i") or die "keep: $!"; print F "file $i\n" x (50 * $i); close(F) or die "keep: $!" }' $M/keep; k=$(cat $M/keep/* | cksum)
	for s in dir rename metamix hdd dir metamix; do echo "--- $t $s $(date +%T)"; sync; mkdir $M/w && cd $M/w || { res "$t $s test folder created" no yes; break; }; o=; [ $s = hdd ] && o="--hdd-bytes 100m"
		timeout -k 5 $((S + 90)) stress-ng --$s 2 $o -t $S --temp-path $M/w 2>&1 | grep -a "successful\|fail\|unsucc\|skipped" | head -12; cd /; rm -rf $M/w; [ -e $M/w ] && r=no || r=yes; res "$t $s removed" $r yes
		# new files over the blocks of the removed directories
		mkdir $M/n; perl -e 'for my $i (1..400) { open(F, ">", "$ARGV[0]/$i") or die "new: $!"; print F "new $i\n" x 3000; close(F) or die "new: $!" }' $M/n; nc=$(ls $M/n | wc -l); n=$(cat $M/n/* | cksum)
		um || { echo UNMOUNT FAILED; exit 1; }; mount -t ext2 $I $M || { echo MOUNT FAILED; exit 1; }
		touch $M/new && w=yes || w=no; res "$t $s writable" $w yes; res "$t $s kept files" "$(cat $M/keep/* | cksum)" "$k"; if [ $nc = 400 ]; then res "$t $s new files" "$(cat $M/n/* | cksum)" "$n"; else echo "NOT TESTED $L $t $s new files: only $nc of 400 created"; fi; rm -rf $M/n; logs | grep -a TESTCOUNT | tail -n 1; done
	um || { echo UNMOUNT FAILED; exit 1; }; gzip -1 -c $I > ~/jr/e2after-soak-$t.gz; rm -f $I; done
echo "PANIC lines: $(logs | grep -a -c PANIC)"; echo "SUMMARY $L: correct $OK, wrong $WRONG"; echo CKU2-END
