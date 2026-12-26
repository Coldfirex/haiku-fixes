#!/bin/sh
# rnrm.sh <label> [trials]: moving a file into a removed directory on BFS. Uses only an image in
# /boot/home/rnr, mounted at /boot/home/rnr/mnt.
L=${1:-nolabel}; N=${2:-3}; D=/boot/home/rnr; M=$D/mnt; I=$D/img; MOUNTED=0; WRONG=0; OK=0
mkdir -p $D $M || exit 1
um() { [ $MOUNTED = 1 ] || return 0; for i in 1 2 3 4 5 6 7 8; do unmount $M 2>/dev/null && { MOUNTED=0; diskimage unregister $I >/dev/null 2>&1; return 0; }; sleep 1; done; echo "UNMOUNT FAILED"; return 1; }
finish() { trap - 0; cd /; um && rm -f $I; echo "RNRM-END $L"; exit $1; }
trap 'finish 1' 0 1 2 15
cf() { echo "  -- $1: checkfs $2"; checkfs $2 $M > $D/cf.out 2>&1; rc=$?; tr '\r' '\n' < $D/cf.out | sed 's/^/  | /'; echo "  -- exit status $rc"; }
res() { [ $2 = $3 ] && { v=CORRECT; OK=$((OK + 1)); } || { v=WRONG; WRONG=$((WRONG + 1)); }; echo "RESULT $L $1: got $2, expected $3: $v"; }
echo "=== $L: bfs $(md5sum < /boot/system/add-ons/kernel/file_systems/bfs | cut -c1-8)"
t=0
while [ $t -lt $N ]; do t=$((t + 1)); echo "--- trial $t"
	rm -f $I; dd if=/dev/zero of=$I bs=1M count=128 2>/dev/null
	mkfs -t bfs -q -o "block_size 2048" $I rnrtest >/dev/null 2>&1 || { echo "MKFS FAILED"; finish 1; }
	mount -t bfs $I $M || { echo "MOUNT FAILED"; finish 1; }; MOUNTED=1
	cf "new volume" -c
	# control: a directory that exists
	mkdir $M/ctl; dd if=/dev/urandom of=$M/c bs=64k count=16 2>/dev/null; (cd $M/ctl && mv ../c .); echo "  control mv: exit $?"
	res "trial $t control file" "$([ -f $M/ctl/c ] && echo there || echo lost)" there
	# the current directory is removed
	mkdir $M/d; dd if=/dev/urandom of=$M/f bs=64k count=64 2>/dev/null; s=$(md5sum < $M/f)
	(cd $M/d && rmdir $M/d && perl -e 'rename("../f", "f") ? print("  rename worked\n") : print("  rename failed: $!\n"); rename("'$M'/f", "f") ? print("  second rename worked\n") : print("  second rename failed: $!\n");')
	sync; ls -la $M | sed 's/^/  | /'
	res "trial $t file moved to a removed directory" "$([ "$(md5sum < $M/f 2>/dev/null)" = "$s" ] && echo there || echo lost)" there
	# a race: one process creates and removes the directory, the other moves files into it
	perl -e 'use strict; my $m = shift; my $p = fork(); if ($p == 0) { while (1) { mkdir("$m/r"); rmdir("$m/r"); } }
		my ($ok, $lost, $fail) = (0, 0, 0); my $end = time() + 20; my $n = 0;
		while (time() < $end) { $n++; open(my $f, ">", "$m/x$n") or die; print $f "data$n"; close($f);
			if (rename("$m/x$n", "$m/r/y")) { if (-e "$m/r/y") { $ok++; unlink("$m/r/y"); } else { $lost++; } } else { $fail++; -e "$m/x$n" or $lost++; unlink("$m/x$n"); } }
		kill(9, $p); waitpid($p, 0); rmdir("$m/r"); print "RACE moved $ok, refused $fail, lost $lost\n";' $M > $D/race.out 2>&1; sed 's/^/  /' $D/race.out
	res "trial $t files lost in the race" "$(sed -n 's/^RACE.*lost //p' $D/race.out)" 0
	sync; cf "after the test" -c
	um || finish 1
done
echo "SUMMARY $L: correct $OK, wrong $WRONG"; finish 0
