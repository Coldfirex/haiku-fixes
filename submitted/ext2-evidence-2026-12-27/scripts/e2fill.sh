#!/bin/sh
# e2fill.sh <label>: ext4 images (64 MB, 1 KB blocks, 8 groups) filled to 80 % and completely; files compared after a remount.
# a = mke2fs default (flex_bg), b = without flex_bg, c = uninit_bg without flex_bg. Images in /boot/home/e2 only.
L=$1; D=/boot/home/e2; M=$D/mnt; mkdir -p $D $M; OK=0; WRONG=0
res() { [ "$2" = "$3" ] && { rv=CORRECT; OK=$((OK+1)); } || { rv=WRONG; WRONG=$((WRONG+1)); }; echo "RESULT $L $1: got $2, expected $3: $rv"; }
um() { for i in 1 2 3 4 5 6; do unmount $M && return 0; sleep 1; done; return 1; }
mo() { for i in 1 2 3 4 5; do mount -t ext2 $1 $M && return 0; echo "mount try $i failed"; sleep 2; done; return 1; }
cat > $D/fill.pl <<'P'
$| = 1; my ($m, $mode, $max) = @ARGV; my $n = 0;
sub data { return sprintf("%08d", shift) x 8192 }
if ($mode eq "write") { my ($fails, $err) = (0, "");
	for my $i (1..$max) { my $ok = 0; if (open(F, ">", "$m/f$i")) { my $r = syswrite(F, data($i)); $err = "$!" if !defined $r; $ok = defined $r && $r == 65536; $err = "short write $r" if defined $r && !$ok; close(F) } else { $err = "open: $!" }
		if ($ok) { $n = $i } else { print STDERR "file $i: $err\n"; last if ++$fails >= 3 } } print "$n\n" }
else { for my $i (1..$max) { open(F, "<", "$m/f$i") or next; local $/; my $x = <F>; close(F); $n++ if $x eq data($i) } print "$n\n" }
P
for t in a-800 b-800 c-800 a-1200 b-1200; do v=${t%-*}; max=${t#*-}; echo "--- fill $t"; (cd $D && tar xzf ~/jr/uninit.tgz) || exit 1
	mo $D/u$v.img || { echo MOUNT FAILED; continue; }
	n=$(perl $D/fill.pl $M write $max); echo "files written: $n"
	[ $max = 800 ] && res "fill $t files written" $n 800 || res "fill $t disk full reported" $([ $n -lt 1000 ] && echo yes || echo no) yes
	res "fill $t files, same mount" $(perl $D/fill.pl $M check $n) $n; sync; sleep 2; um || { echo UNMOUNT FAILED; exit 1; }; sleep 2
	gzip -1 -c $D/u$v.img > ~/jr/e2after-fill-$t.gz
	if mo $D/u$v.img; then res "fill $t files after remount" $(perl $D/fill.pl $M check $n) $n; rm -f $M/f1; touch $M/new && w=yes || w=no; res "fill $t writable after remount" $w yes; um; else res "fill $t remount" failed done; fi
done; rm -f $D/u?.img; echo "SUMMARY-FILL $L: correct $OK, wrong $WRONG"
