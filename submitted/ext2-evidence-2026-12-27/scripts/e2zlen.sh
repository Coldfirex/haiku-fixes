#!/bin/sh
# e2zlen.sh <label>: shorten and remove files that have an extent stored with a length of 0. Images in /boot/home/e2 only.
L=$1; D=/boot/home/e2; M=$D/mnt; mkdir -p $D $M; OK=0; WRONG=0
res() { [ "$2" = "$3" ] && { rv=CORRECT; OK=$((OK+1)); } || { rv=WRONG; WRONG=$((WRONG+1)); }; echo "RESULT $L $1: got $2, expected $3: $rv"; }
um() { for um_i in 1 2 3 4 5 6; do unmount $M && return 0; sleep 1; done; return 1; }
lim() { "$@" > $D/lim.out 2>&1 & p=$!; i=0; while kill -0 $p 2>/dev/null && [ $i -lt 30 ]; do sleep 1; i=$((i+1)); done; kill -0 $p 2>/dev/null && echo hangs || cat $D/lim.out; }
cat > $D/zl.pl <<'P'
my ($op, $f, $s) = @ARGV;
if ($op eq "cut") { open(F, "+<", $f) or die; print truncate(F, $s) ? "done" : "refused"; close F; exit }
if ($op eq "rm") { print unlink($f) ? "done" : "refused"; exit }
open(F, "<", $f) or die; my $x; { local $/; $x = <F> } my $n = 0; for my $b (0..4) { $n++ if substr($x, $b * 4096, 4096) eq substr(sprintf("%-3sB%03d.", "w", $b) x 512, 0, 4096) } print $n;
P
(cd $D && tar xzf ~/jr/zl.tgz) || exit 1; echo "--- extents without a length"; mount -t ext2 $D/zl.img $M || { echo MOUNT FAILED; exit 1; }
res "cut inside such an extent" "$(lim perl $D/zl.pl cut $M/z1 40960)" refused; res "size after it" "$(stat -c %s $M/z1)" 163840
res "cut before such an extent" "$(lim perl $D/zl.pl cut $M/w 20480)" "done"; res "remove such a file" "$(lim perl $D/zl.pl rm $M/z2)" "done"
echo new > $M/new; sync; sleep 2; um || { echo UNMOUNT FAILED; exit 1; }; mount -t ext2 $D/zl.img $M || { echo MOUNT FAILED; exit 1; }
res "right blocks after remount" "$(perl $D/zl.pl check $M/w)" 5; res "files after remount" "$(cd $M; echo $(ls | grep -v lost))" "new w z1"
um; gzip -1 -c $D/zl.img > ~/jr/e2after-zlen.gz; rm -f $D/zl.img; echo "SUMMARY $L: correct $OK, wrong $WRONG"; echo CKU2-END
