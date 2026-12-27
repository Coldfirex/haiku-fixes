#!/bin/sh
# e2join.sh <label>: 20 files with a data block, a hole, and a free block behind the data block on the disk; append to each. Images in /boot/home/e2 only.
L=$1; D=/boot/home/e2; M=$D/mnt; mkdir -p $D $M; OK=0; WRONG=0
res() { [ "$2" = "$3" ] && { rv=CORRECT; OK=$((OK+1)); } || { rv=WRONG; WRONG=$((WRONG+1)); }; echo "RESULT $L $1: got $2, expected $3: $rv"; }
um() { for um_i in 1 2 3 4 5 6; do unmount $M && return 0; sleep 1; done; return 1; }
cat > $D/jo.pl <<'P'
my ($m, $mode) = @ARGV; my $good = 0;
for my $k (reverse 1..20) { if ($mode eq "write") { open(F, ">>", "$m/j$k") or die; syswrite(F, chr(96 + $k) x 4096) == 4096 or die "write: $!"; close F; next }
open(F, "<", "$m/j$k") or next; sysread(F, my $x, 50000); $good++ if $x eq ("A" x 4096) . ("\0" x 36864) . (chr(96 + $k) x 4096) } print $good if $mode ne "write";
P
(cd $D && tar xzf ~/jr/join.tgz) || exit 1; echo "--- join"; mount -t ext2 $D/join.img $M || { echo MOUNT FAILED; exit 1; }
perl $D/jo.pl $M write || echo WRITING FAILED; res "right files, same mount" "$(perl $D/jo.pl $M check)" 20; sync; sleep 3
um || { echo UNMOUNT FAILED; exit 1; }; mount -t ext2 $D/join.img $M || { echo MOUNT FAILED; exit 1; }; res "right files after remount" "$(perl $D/jo.pl $M check)" 20
um; gzip -1 -c $D/join.img > ~/jr/e2after-join.gz; rm -f $D/join.img; echo "SUMMARY $L: correct $OK, wrong $WRONG"; echo CKU2-END
