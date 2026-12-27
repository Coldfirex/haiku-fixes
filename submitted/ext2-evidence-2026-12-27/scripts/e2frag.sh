#!/bin/sh
# e2frag.sh <label>: a file with 1000 extents and holes between them (4 KB data, 4 KB hole); read it, overwrite block 900, append. Images in /boot/home/e2 only.
L=$1; D=/boot/home/e2; M=$D/mnt; mkdir -p $D $M; OK=0; WRONG=0
res() { [ "$2" = "$3" ] && { rv=CORRECT; OK=$((OK+1)); } || { rv=WRONG; WRONG=$((WRONG+1)); }; echo "RESULT $L $1: got $2, expected $3: $rv"; }
um() { for um_i in 1 2 3 4 5 6; do unmount $M && return 0; sleep 1; done; return 1; }
cat > $D/fr.pl <<'P'
my ($f, $mode) = @ARGV; my ($good, $first) = (0, "none");
if ($mode eq "write") { open(F, "+<", $f) or die; sysseek(F, 900 * 8192, 0); my $r = syswrite(F, "X" x 4096); print defined $r ? "written" : "refused"; exit }
open(F, "<", $f) or die; my $n = $mode eq "start" ? 19 : 999; my $o = $mode eq "start" ? 4096 : 0; for my $k (0..$n) { my $want = substr(sprintf("BLOCK%06d\n", $k) x 342, 0, 4092); $want = "X" x 4092 if $mode eq "new" && $k == 900; sysseek(F, $o + $k * 8192, 0); sysread(F, my $x, 4092); if ($x eq $want) { $good++ } elsif ($first eq "none") { $first = $k } }
print STDERR "first wrong block: $first\n"; print $good;
P
(cd $D && tar xzf ~/jr/frag.tgz) || exit 1; echo "--- frag"; mount -t ext2 $D/frag.img $M || { echo MOUNT FAILED; exit 1; }
res "right data blocks" "$(perl $D/fr.pl $M/frag check)" 1000
res "right data blocks of a file that starts with a hole" "$(perl $D/fr.pl $M/start start)" 20
[ "$2" = read ] && { um; echo "SUMMARY $L: correct $OK, wrong $WRONG"; echo CKU2-END; exit; }
res "overwrite block 900" "$(perl $D/fr.pl $M/frag write)" written; dd if=/dev/zero bs=4096 count=2 2>/dev/null | tr '\0' 'B' >> $M/frag; sync; sleep 3
um || { echo UNMOUNT FAILED; exit 1; }; mount -t ext2 $D/frag.img $M || { echo MOUNT FAILED; exit 1; }
res "right data blocks after remount" "$(perl $D/fr.pl $M/frag new)" 1000; res "appended data after remount" "$(tail -c 8192 $M/frag | tr -d -c B | wc -c | tr -d ' ')" 8192
um; gzip -1 -c $D/frag.img > ~/jr/e2after-frag.gz; rm -f $D/frag.img; 
echo "--- mounted image file with holes"; I=/boot/home/e2inner; mkdir -p $I; bg() { ( "$@" ) > /dev/null 2>&1 & bp=$!; bi=0; while kill -0 $bp 2>/dev/null && [ $bi -lt 60 ]; do sleep 1; bi=$((bi+1)); done; kill -0 $bp 2>/dev/null && echo "hangs" || echo "ended"; }
mount -t ext2 $D/outer.img $M && mount -t ext2 $M/inner.img $I || { echo MOUNT FAILED; exit 1; }
dd if=/dev/zero of=$I/x bs=65536 count=16 2>/dev/null; res "sync with changes in the inner volume" "$(bg sync)" ended; sleep 3
res "another file on the outer volume" "$(bg dd if=/dev/zero of=$M/y bs=65536 count=16)" ended; res "unmount the inner volume" "$(bg unmount $I)" ended; res "unmount the outer volume" "$(bg unmount $M)" ended
gzip -1 -c $D/outer.img > ~/jr/e2after-outer.gz; rm -f $D/outer.img
echo "SUMMARY $L: correct $OK, wrong $WRONG"; echo CKU2-END
