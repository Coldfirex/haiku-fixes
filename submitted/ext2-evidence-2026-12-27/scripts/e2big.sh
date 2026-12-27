#!/bin/sh
# e2big.sh <label>: a 400 MB file resized to its full length first, then written, on a 1 GB ext4 image with 4 KB blocks. Images in /boot/home/e2 only.
L=$1; D=/boot/home/e2; M=$D/mnt; mkdir -p $D $M; OK=0; WRONG=0; N=400
res() { [ "$2" = "$3" ] && { rv=CORRECT; OK=$((OK+1)); } || { rv=WRONG; WRONG=$((WRONG+1)); }; echo "RESULT $L $1: got $2, expected $3: $rv"; }
um() { for um_i in 1 2 3 4 5 6; do unmount $M && return 0; sleep 1; done; return 1; }
(cd $D && tar xzf ~/jr/big.tgz && rm -f big.img && gunzip big.img.gz) || exit 1; df $D | tail -n 1
cat > $D/big.pl <<'P'
my ($m, $mode, $n) = @ARGV; my ($ok, $zero, $first) = (0, 0); sub d { return sprintf("%08d", $_[0]) x 131072 }
if ($mode ne "check") { open(F, ">", "$m/big") or die; if ($mode eq "resize") { truncate(F, $n * 1048576) or die "truncate: $!" } for (1..$n) { my $r = syswrite(F, d($_)); die "write $_: $!" if !defined $r || $r != 1048576 } close(F) }
else { open(F, "<", "$m/big") or die; for (1..$n) { my $x = ""; my $r = sysread(F, $x, 1048576); if (defined $r && $r == 1048576 && $x eq d($_)) { $ok++ } else { $first = $_ if !$first; $zero++ if defined $r && $x !~ /[^\0]/ } sysseek(F, $_ * 1048576, 0) } print STDERR "first wrong MB: $first, MBs of zeros: $zero\n" if $first; print "$ok\n" }
P
echo "--- big file"; mount -t ext2 $D/big.img $M || { echo MOUNT FAILED; exit 1; }; perl $D/big.pl $M ${MODE:-resize} $N || echo WRITING FAILED; sleep 5; sync; sleep 5; um || { echo UNMOUNT FAILED; exit 1; }
mount -t ext2 $D/big.img $M || { echo MOUNT FAILED; exit 1; }; res "right MBs of the big file after remount" "$(perl $D/big.pl $M check $N)" $N; f=$(df $M | tail -n 1); echo "$f"
echo "--- remove it"; sync; rm $M/big & p=$!; i=0; while kill -0 $p 2>/dev/null && [ $i -lt 60 ]; do sleep 1; i=$((i+1)); done; kill -0 $p 2>/dev/null && r=no || r=yes; res "big file removed within 60 s" $r yes
[ $r = no ] && { echo "SUMMARY $L: correct $OK, wrong $WRONG"; echo CKU2-END; exit; }; sleep 5; um; perl -e 'open(F, "<", $ARGV[0]); seek(F, 1024 + 12, 0); read(F, $x, 4); print "free blocks at the end: ", unpack("V", $x), "\n"' $D/big.img; gzip -1 -c $D/big.img > ~/jr/e2after-big.gz; rm -f $D/big.img
echo "SUMMARY $L: correct $OK, wrong $WRONG"; echo CKU2-END
