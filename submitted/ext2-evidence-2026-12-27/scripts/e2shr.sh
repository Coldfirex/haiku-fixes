#!/bin/sh
# e2shr.sh <label>: 20 files with blocks 0-9, a hole of 2 blocks, and blocks 12-29; shorten each to 5 blocks and compare what is left. Images in /boot/home/e2 only.
L=$1; D=/boot/home/e2; M=$D/mnt; mkdir -p $D $M; OK=0; WRONG=0
res() { [ "$2" = "$3" ] && { rv=CORRECT; OK=$((OK+1)); } || { rv=WRONG; WRONG=$((WRONG+1)); }; echo "RESULT $L $1: got $2, expected $3: $rv"; }
um() { for um_i in 1 2 3 4 5 6; do unmount $M && return 0; sleep 1; done; return 1; }
cat > $D/sh.pl <<'P'
my ($m, $mode) = @ARGV; my $good = 0; my %f;
for my $k (1..20) { if ($mode eq "cut") { open(F, "+<", "$m/s$k") or die; truncate(F, 20480) or print STDERR "s$k: $!\n"; close F; next }
open(F, "<", "$m/s$k") or next; my $x; { local $/; $x = <F> } my $w = join("", map { sprintf("K%02dB%02d..", $k, $_) x 512 } 0..4); if ($x eq $w) { $good++; next }
for my $b (0..4) { $f{$b}++ if substr($x, $b * 4096, 4096) ne substr($w, $b * 4096, 4096) } }
print STDERR "wrong blocks: ", join(" ", map { "$_ in $f{$_} files" } sort keys %f), "\n" if %f; print $good if $mode ne "cut";
P
(cd $D && tar xzf ~/jr/shr.tgz) || exit 1; echo "--- shorten"; mount -t ext2 $D/shr.img $M || { echo MOUNT FAILED; exit 1; }
perl $D/sh.pl $M cut & p=$!; i=0; while kill -0 $p 2>/dev/null && [ $i -lt 40 ]; do sleep 1; i=$((i+1)); done; res "all files shortened" "$(kill -0 $p 2>/dev/null && echo hangs || echo yes)" yes; sync; sleep 2
um || { echo UNMOUNT FAILED; exit 1; }; mount -t ext2 $D/shr.img $M || { echo MOUNT FAILED; exit 1; }; res "right files after remount" "$(perl $D/sh.pl $M check)" 20
um; gzip -1 -c $D/shr.img > ~/jr/e2after-shr.gz; rm -f $D/shr.img; echo "SUMMARY $L: correct $OK, wrong $WRONG"; echo CKU2-END
