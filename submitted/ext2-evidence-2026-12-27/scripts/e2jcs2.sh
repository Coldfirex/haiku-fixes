#!/bin/sh
# e2jcs.sh <label>: is the checksum of the journal super block right while the volume is mounted and after unmounting? Images in /boot/home/e2 only.
L=$1; D=/boot/home/e2; M=$D/mnt; I=$D/img.jcs; mkdir -p $D $M || exit 1; OK=0; WRONG=0
res() { [ "$2" = "$3" ] && { rv=CORRECT; OK=$((OK+1)); } || { rv=WRONG; WRONG=$((WRONG+1)); }; echo "RESULT $L $1: got $2, expected $3: $rv"; }
um() { for um_i in 1 2 3 4 5 6; do unmount $M && return 0; sleep 1; done; return 1; }
cat > $D/jcs.pl <<'P'
my ($f, $o) = @ARGV; open(F, "<", $f) or die; seek(F, $o, 0); read(F, my $b, 1024) == 1024 or die;
my @h = unpack("N9", $b); $h[0] == 0xc03b3998 or die "no journal super block\n"; my $inc = unpack("N", substr($b, 40, 4)); my $s = unpack("N", substr($b, 252, 4));
print STDERR sprintf("  sequence %d, start %d, incompatible %x, checksum %08x\n", $h[6], $h[7], $inc, $s);
if (!($inc & 16)) { print $s == 0 ? "none" : "unexpected"; exit }
substr($b, 252, 4) = "\0\0\0\0"; my $c = 0xffffffff; for (unpack("C*", $b)) { $c ^= $_; for my $i (1..8) { $c = $c & 1 ? ($c >> 1) ^ 0x82f63b78 : $c >> 1 } }
print $c == $s ? "right" : "wrong";
P
cs() { perl $D/jcs.pl $I $O; }
(cd $D && tar xzf ~/jr/cs.tgz) || exit 1
for t in c4:45056:right c4s:36864:right c1:16778240:right n4:45056:none; do n=${t%%:*}; O=${t#*:}; E=${O#*:}; O=${O%:*}; echo "--- $n"; cp $D/$n.img $I
	res "$n before" $(cs) $E; mount -t ext2 $I $M || { echo MOUNT FAILED; exit 1; }; res "$n mounted" $(cs) $E; gzip -1 -c $I > ~/jr/e2after-jcs-$n-mounted.gz
	# several log writes: the log is written about 2 s after the last change; no sync here
	for r in 1 2 3 4 5; do mkdir $M/d$r; perl -e 'open(F, ">", $ARGV[0]) or die; print F "y" x 30000; close(F)' $M/d$r/new; sleep 5; res "$n after change $r" $(cs) $E; done
	um || { echo UNMOUNT FAILED; exit 1; }; res "$n unmounted" $(cs) $E; gzip -1 -c $I > ~/jr/e2after-jcs-$n-unmounted.gz
	mount -t ext2 $I $M || { echo MOUNT FAILED; exit 1; }; res "$n files after the next mount" "$(cat $M/d?/new | tr -d y | wc -c | tr -d ' ') $(cat $M/d?/new | wc -c | tr -d ' ')" "0 150000"; um || { echo UNMOUNT FAILED; exit 1; }; done
rm -f $I; echo "SUMMARY $L: correct $OK, wrong $WRONG"; echo "PANIC lines: $(cat /var/log/syslog.old /var/log/syslog 2>/dev/null | grep -a -c PANIC)"
echo CKU2-END
