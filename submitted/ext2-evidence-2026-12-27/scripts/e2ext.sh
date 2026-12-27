#!/bin/sh
# e2ext.sh <label>: two files grow in turn by 1 KB each, so that every block is an extent of its own. Images in /boot/home/e2 only.
# 1 KB blocks: 4 extents in the inode, 84 a block: 2 levels from 337 extents on, a second index block from 7057 on.
L=$1; D=/boot/home/e2; M=$D/mnt; mkdir -p $D $M; OK=0; WRONG=0
res() { [ "$2" = "$3" ] && { rv=CORRECT; OK=$((OK+1)); } || { rv=WRONG; WRONG=$((WRONG+1)); }; echo "RESULT $L $1: got $2, expected $3: $rv"; }
um() { for i in 1 2 3 4 5 6; do unmount $M && return 0; sleep 1; done; return 1; }
(cd $D && tar xzf ~/jr/uninit.tgz) || exit 1
cat > $D/ext.pl <<'P'
use strict; use IO::Handle; my ($m, $mode, $n) = @ARGV; my $good = 0;
sub data { my ($f, $i) = @_; return sprintf("%s%07d", $f, $i) x 128 }
if ($mode eq "write") { my %h; for my $f ("a", "b") { open($h{$f}, ">", "$m/$f") or die "open: $!" }
	for my $i (1..$n) { for my $f ("a", "b") { my $r = syswrite($h{$f}, data($f, $i)); die "write $f $i: $!" if !defined $r || $r != 1024 } if ($i % 200 == 0) { sleep(3); system("sync"); print "$i\n" if $i % 1000 == 0; STDOUT->flush } } close($h{$_}) for ("a", "b") }
else { for my $f ("a", "b") { my $first; open(F, "<", "$m/$f") or next; for my $i (1..$n) { my $r = sysread(F, my $x, 1024); if (defined $r && $r == 1024 && $x eq data($f, $i)) { $good++ } elsif (!$first) { $first = $i; print STDERR "$f: first wrong block $i, read ", defined $r ? $r : "error $!", ", ", substr($x || "", 0, 8) =~ tr/\0//, " zeros\n" } sysseek(F, $i * 1024, 0) } close(F) } print "$good\n" }
P
for n in ${N:-300 1500 8000}; do echo "--- extents $n"; cp $D/ua.img $D/img; mount -t ext2 $D/img $M || { echo MOUNT FAILED; continue; }
	perl $D/ext.pl $M write $n || echo WRITING FAILED; sleep 5; sync
	res "$n blocks, same mount" "$(perl $D/ext.pl $M check $n)" $((2*n)); um || { echo UNMOUNT FAILED; exit 1; }
	mount -t ext2 $D/img $M || { echo MOUNT FAILED; continue; }
	res "$n blocks after remount" "$(perl $D/ext.pl $M check $n)" $((2*n)); um; gzip -1 -c $D/img > ~/jr/e2after-ext$n.gz
	mount -t ext2 $D/img $M && { rm $M/a $M/b; sleep 5; sync; res "$n files left after removing them" "$(ls $M | grep -v lost | wc -l | tr -d ' ')" 0; um; gzip -1 -c $D/img > ~/jr/e2after-extrm$n.gz; }
done; rm -f $D/img; grep -a "ext2" /var/log/syslog | tail -n 8; echo "SUMMARY $L: correct $OK, wrong $WRONG"; echo CKU2-END
