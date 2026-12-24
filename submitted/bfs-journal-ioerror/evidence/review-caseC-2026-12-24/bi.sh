#!/bin/sh
# bi.sh prep|err <A|B>|check <A|B>: bfs-journal-ioerror step 2 under the kernel.
# The test drive is the 256 MiB NVMe disk (a blkdebug drive in the err boot).
M=/mnt/bi; mkdir -p $M
DEV=""; for d in /dev/disk/nvme/*/raw; do [ "$(dd if=$d bs=1048576 skip=255 count=2 2>/dev/null | wc -c)" -eq 1048576 ] && DEV=$d; done
[ -n "$DEV" ] || { echo "NODEV"; exit 1; }
df | grep -q "$(dirname $DEV)" && { echo "MOUNTED ALREADY"; exit 1; }
u32() { od -An -tu4 -j $1 -N4 $DEV | tr -d ' '; }
u16() { od -An -tu2 -j $1 -N2 $DEV | tr -d ' '; }
umnt() { local i=1; while [ $i -le 60 ]; do timeout 120 unmount $M 2>/dev/null && { [ $i = 1 ] || echo "unmount took $i tries"; return 0; }; sleep 2; i=$((i+1)); done; unmount $M; }
mark() { wc -l < /var/log/syslog | tr -d ' ' > ~/jr/bi-mark; }
since() { tail -n +$(( $(cat ~/jr/bi-mark) + 1 )) /var/log/syslog | grep -a "bfs-test\|bfs\|journal\|transaction\|could not write\|PANIC\|panic\|nvme" | sort | uniq -c | sort -rn | head -25; }
echo "device $DEV"
case $1 in
prep)
	mkfs -t bfs -q -o "block_size 2048" $DEV bi > /dev/null 2>&1 || { echo "MKFS FAILED"; exit 1; }
	mount -t bfs $DEV $M || { echo "MOUNT FAILED"; exit 1; }
	head -c 300000 /dev/urandom > ~/jr/bi-data
	mkdir $M/before && cp ~/jr/bi-data $M/before/data && sync && umnt || { echo "PREP FAILED"; exit 1; }
	BS=$(u32 552); SHIFT=$(u32 588); LAG=$(u32 600); LST=$(u16 604); LLEN=$(u16 606)
	RAG=$(u32 628); RST=$(u16 632)
	LOG=$(( (LAG << SHIFT) + LST )); ROOTB=$(( (RAG << SHIFT) + RST ))
	echo "PREP OK bs $BS log blocks $LOG..$((LOG + LLEN - 1)) root inode block $ROOTB"
	echo "SECTORS bitmap $(( 1 * BS / 512 )) root $(( ROOTB * BS / 512 ))"
	LOGEND=$(u32 616); NEXT=$(( LOG + LOGEND % LLEN ))
	echo "LOGSECTORS $(( NEXT * BS / 512 )) $(( (NEXT + 1) * BS / 512 )) $(( (NEXT + 2) * BS / 512 )) $(( (NEXT + 3) * BS / 512 ))"
	sync;;
err)
	mark
	mount -t bfs $DEV $M || { echo "MOUNT FAILED"; exit 1; }
	if [ "$2" = C ]; then
		# write errors on the next log blocks: fsync() right away, before the
		# idle flush, writes the log itself and must report the failure
		timeout 120 perl -MIO::Handle -e 'open(my $h, ">", $ARGV[0]) or die "open: $!\n"; print $h ("x" x 300000); $h->flush; print "fsync 1: ", ($h->sync ? "ok" : "$!"), "\n"; print "fsync 2: ", ($h->sync ? "ok" : "$!"), "\n"' $M/c-data
	elif [ "$2" = A ]; then
		timeout 240 sh -c "mkdir $M/during; cp ~/jr/bi-data $M/during/data; echo cp rc \$?; sync; echo sync1 done; mkdir $M/after; touch $M/after/x; sync; echo sync2 done; cp ~/jr/bi-data $M/before/data2; echo cp2 rc \$?; sync; echo sync3 done"
	else
		mkdir $M/many; timeout 400 perl -e 'my $f = 0; for my $i (0 .. 2999) { if (open(my $h, ">", "$ARGV[0]/file-with-a-long-name-$i")) { close $h } else { $f++ } if ($i % 5 == 0) { open(my $p, ">", "/tmp/bprog"); print $p "$i $f\n"; close $p } } print "creates failed $f\n"' $M/many; echo "creates rc $?"; timeout 200 sync; echo "sync rc $?"
	fi
	echo "ops rc $?"
	touch $M/ro-test 2>/dev/null; echo "write after the failure: rc $?"
	perl -MIO::Handle -e 'open(my $h, "<", $ARGV[0]) or die "open: $!\n"; print $h->sync ? "fsync after the failure: ok\n" : "fsync after the failure: $!\n"' $M/before/data
	umnt; echo "unmount rc $?"
	df | grep -q " $M\$\|$M " && echo "STILL MOUNTED"
	echo "--- syslog since mount:"; since;;
check)
	mark
	mount -t bfs $DEV $M || { echo "MOUNT FAILED (replay)"; since; exit 1; }
	ls $M; [ -d $M/many ] && echo "many: $(ls $M/many | wc -l) files"
	for f in before/data during/data; do [ -e $M/$f ] || { echo "$f: missing"; continue; }; cmp -s ~/jr/bi-data $M/$f && echo "$f: intact" || echo "$f: DAMAGED"; done
	timeout 300 checkfs -c $M > ~/jr/bi-cf.txt 2>&1; echo "checkfs exit $?"; tr "\r" "\n" < ~/jr/bi-cf.txt | grep -av "nodes processed" | grep -a .
	umnt; echo "unmount rc $?"
	echo "--- syslog since mount:"; since;;
esac
