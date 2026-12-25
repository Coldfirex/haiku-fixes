#!/bin/sh
# ap.sh <label>: #1718 rebase test (bfs_write: O_APPEND through Inode::Append() inside the full-volume retry).
# pwr: 6 processes append 20000 numbered 32-byte lines each through O_APPEND; every line is checked.
# full: 64 MiB volume, 2 KiB blocks; an 8 MiB file is written, the rest is filled, the 8 MiB file is deleted
#   (its blocks are pending frees until the log is written), then 6 MiB are written at once, through
#   O_APPEND and (on a fresh volume) through a plain write at the end: it fits only after the retry.
#   The size must grow by exactly 6 MiB, and the new part must hold what was written.
L=$1; D=~/ap; M=/mnt/ap; mkdir -p $D $M
um() { local i; for i in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15; do unmount $M 2>/dev/null && return 0; sleep 1; done
	echo "UNMOUNT FAILED: $(unmount $M 2>&1)"; return 1; }
fresh() { I=$D/img; um 2>/dev/null; diskimage unregister $I > /dev/null 2>&1; rm -f $I
	dd if=/dev/zero of=$I bs=1M count=64 2>/dev/null
	mkfs -t bfs -q -o "block_size 2048" $I ap > /dev/null 2>&1 || { echo "MKFS FAILED"; exit 1; }
	mount -t bfs $I $M || { echo "MOUNT FAILED"; exit 1; }; }
cf() { sync; checkfs -c $M > $D/cf.out 2>&1; rc=$?; tr '\r' '\n' < $D/cf.out | grep -a "not alloc\|already set\|could be f\|(inode ="; echo "checkfs -c rc=$rc"; }
echo "=== $L: bfs $(md5sum < /boot/system/add-ons/kernel/file_systems/bfs | cut -c1-8), kernel $(uname -v)"

fresh
for r in 1 2; do
	rm -f $M/log
	for w in 1 2 3 4 5 6; do
		perl -e 'my ($f, $w) = @ARGV; open(my $h, ">>", $f) or die "open: $!"; binmode $h;
			for my $i (1 .. 20000) { my $l = sprintf("w%d-%06d-", $w, $i); $l .= "x" x (31 - length($l)); $l .= "\n";
				syswrite($h, $l) == 32 or die "short write: $!"; }' $M/log $w &
	done
	wait
	perl -e 'my %seen; my ($bad, $twice) = (0, 0); my $n = 0;
		open(my $h, "<", $ARGV[0]) or die; binmode $h; my $buf;
		while (read($h, $buf, 32) == 32) { $n++;
			if ($buf =~ /^w([1-6])-(\d{6})-x+\n$/ && length($buf) == 32) { $twice++ if $seen{"$1-$2"}++; } else { $bad++; } }
		my $missing = 120000 - scalar(keys %seen);
		printf "PWR round %d: %d lines, %d missing, %d bad, %d twice, size %d\n", $ARGV[1], $n, $missing, $bad, $twice, -s $ARGV[0];' $M/log $r
done
cf; um

for mode in append write; do
	fresh
	echo start > $M/a
	dd if=/dev/urandom of=$M/big bs=1M count=8 2>/dev/null; sync
	dd if=/dev/zero of=$M/fill bs=64k 2>/dev/null; sync
	echo "$mode: free before the delete: $(df $M | awk '/Free Blocks/ {print}' | head -1)$(df -h $M 2>/dev/null | tail -1)"
	dd if=/dev/urandom of=$D/six bs=1M count=6 2>/dev/null
	s0=$(wc -l < /var/log/syslog)
	rm $M/big
	perl -e 'use Fcntl; my ($f, $s, $mode) = @ARGV; local $/; open(my $i, "<", $s) or die; binmode $i; my $d = <$i>;
		my $flags = O_WRONLY | ($mode eq "append" ? O_APPEND : 0);
		sysopen(my $h, $f, $flags) or die "open: $!"; binmode $h;
		sysseek($h, 0, 2) if $mode ne "append";
		my $n = syswrite($h, $d); printf "FULL %s: wrote %s of %d\n", $mode, defined $n ? $n : "error ($!)", length($d);' $M/a $D/six $mode
	sleep 1; echo "FULL $mode: retries logged: $(tail -n +$((s0 + 1)) /var/log/syslog | grep -c 'bfs-test: retry')"
	sz=$(wc -c < $M/a); echo "FULL $mode: size $sz (want $((6 + 6 * 1048576)))"
	tail -c 6291456 $M/a | md5sum | cut -c1-32 > $D/m1; md5sum < $D/six | cut -c1-32 > $D/m2
	cmp -s $D/m1 $D/m2 && echo "FULL $mode: content ok" || echo "FULL $mode: CONTENT DIFFERS"
	cf; um
done
diskimage unregister $D/img > /dev/null 2>&1; rm -f $D/img $D/six; echo "AP-END $L"
