#!/bin/sh
# e2map.sh <label>: a file is read, cut to a size inside a block, and appended to; then compared after a remount. Images in /boot/home/e2 only.
L=$1; D=/boot/home/e2; M=$D/mnt; mkdir -p $D $M; OK=0; WRONG=0
res() { [ "$2" = "$3" ] && { rv=CORRECT; OK=$((OK+1)); } || { rv=WRONG; WRONG=$((WRONG+1)); }; echo "RESULT $L $1: got $2, expected $3: $rv"; }
um() { for um_i in 1 2 3 4 5 6; do unmount $M && return 0; sleep 1; done; return 1; }
(cd $D && tar xzf ~/jr/hole.tgz) || exit 1; echo "--- map"; mount -t ext2 $D/hole.img $M || { echo MOUNT FAILED; exit 1; }
cat > $D/map.pl <<'P'
my ($m, $mode) = @ARGV; my $good = 0;
for my $f (1..20) { my $cut = 4096 + $f * 200; my $want = ("a" x $cut) . ("b" x 1000);
	if ($mode eq "write") { open(F, "+>", "$m/m$f") or die "open: $!"; syswrite(F, "a" x 8192) == 8192 or die; system("sync") if $f % 5 == 0; sysseek(F, 0, 0); sysread(F, my $x, 8192); push(@h, $f); truncate(F, $cut) or die "truncate: $!"; sysseek(F, $cut, 0); syswrite(F, "b" x 1000) == 1000 or die "append: $!"; close(F) }
	else { open(F, "<", "$m/m$f") or next; my $n = sysread(F, my $x, 20000); if ($x eq $want) { $good++ } else { my $p = 0; $p++ while $p < length($want) && substr($x, $p, 1) eq substr($want, $p, 1); print STDERR "m$f: size $n, first wrong byte $p\n" } } }
print $good if $mode ne "write";
P
perl $D/map.pl $M write || echo WRITING FAILED; sync; sleep 3; res "right files, same mount" "$(perl $D/map.pl $M check)" 20
um || { echo UNMOUNT FAILED; exit 1; }; mount -t ext2 $D/hole.img $M || { echo MOUNT FAILED; exit 1; }; res "right files after remount" "$(perl $D/map.pl $M check)" 20
um; gzip -1 -c $D/hole.img > ~/jr/e2after-map.gz; rm -f $D/hole.img; echo "SUMMARY $L: correct $OK, wrong $WRONG"; echo CKU2-END
