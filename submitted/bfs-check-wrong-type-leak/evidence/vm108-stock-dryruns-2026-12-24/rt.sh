#!/bin/sh
# rt.sh <label> [noreq2]: #2073 review tests on a running system, 32 MiB image files with 2 KiB blocks.
# open: a big attribute (own inode) loses S_ATTR, so it is a plain file in its attribute directory (a wrong
#   type); wth opens it as a file through an entry_ref and keeps it open while checkfs removes it; new files
#   fill the volume, wth writes 3000 bytes of 0xAA through the old descriptor, the files are compared after a
#   remount. Unless noreq2: after the close, delete a file and run checkfs -c on the same mount (request 2).
# file/attr/dir: nothing open; the victim gets S_ATTR in its mode; checkfs -c after the repair shows what was
#   left for the next check.
L=$1; R2=${2:-req2}; D=~/rt; M=/mnt/rt; mkdir -p $D $M
syl() { wc -l < /var/log/syslog; }
newsys() { tail -n +$(($1 + 1)) /var/log/syslog | grep -a "bfs\|PANIC\|ASSERT" | grep -av "mounted \"wt\"" | head -20; }
mkimg() { # <case>: fresh image with the victim, damaged while unmounted
	I=$D/img-$1; unmount $M 2>/dev/null; diskimage unregister $I > /dev/null 2>&1
	rm -f $I; dd if=/dev/zero of=$I bs=1M count=32 2>/dev/null
	mkfs -t bfs -q -o "block_size 2048" $I wt > /dev/null 2>&1 || { echo "MKFS FAILED"; return 1; }
	mount -t bfs $I $M || { echo "MOUNT FAILED"; return 1; }
	dd if=/dev/urandom of=$D/v bs=1k count=256 2>/dev/null
	case $1 in
	attr|open) cp $D/v $M/wt_victim; addattr -t string bigattr "$(head -c 3000 /dev/zero | tr '\0' x)" $M/wt_victim;;
	dir) mkdir $M/wt_victim; cp $D/v $M/wt_victim/child;;
	*) cp $D/v $M/wt_victim;;
	esac
	echo keep > $M/keep; sync; um || return 1
	diskimage unregister $I > /dev/null 2>&1
	if [ $1 = open ]; then
		set -- $(perl ~/jr/wta.pl $I); echo "open: attribute inodes changed: $1 (want 1), attribute directory $2"
		[ "$1" = 1 ] || return 1; ADIR=$2
	else
		n=$(perl ~/jr/wtn.pl $I wt_victim 2>/dev/null); echo "$1: inodes changed: $n (want 1)"; [ "$n" = 1 ] || return 1
	fi
	mount -t bfs $I $M || { echo "MOUNT FAILED"; return 1; }; }
um() { # unmount $M; the volume may be busy for a moment after writes
	local i; for i in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15; do unmount $M 2>/dev/null && return 0; sleep 1; done
	echo "UNMOUNT FAILED: $(unmount $M 2>&1)"; return 1; }
cf() { # <args>: checkfs, all output, exit status
	sync; 	echo "--- checkfs $*"; checkfs $* $M > $D/cf.out 2>&1; rc=$?
	tr '\r' '\n' < $D/cf.out | grep -av '^ *$'; echo "checkfs rc=$rc"; }
fill() { # <prefix> <KiB>: files until the volume is full, md5 of each
	local i=0; while :; do i=$((i + 1))
		dd if=/dev/urandom of=$M/$1$i bs=1k count=$2 2>/dev/null || { rm -f $M/$1$i; break; }
		[ $(wc -c < $M/$1$i) = $(($2 * 1024)) ] || { rm -f $M/$1$i; break; }
		md5sum $M/$1$i >> $D/md5; [ $i -ge 2000 ] && break; done; }
echo "=== $L ($R2): bfs $(md5sum < /boot/system/add-ons/kernel/file_systems/bfs | cut -c1-8), kernel $(uname -v)"

# open case
mkimg open || exit 1
rm -f $D/go-write $D/go-close $D/h.out
~/jr/wth $M $ADIR bigattr $D > $D/h.out 2>&1 &
HP=$!; sleep 2; cat $D/h.out
grep -q OPENED $D/h.out || { kill $HP; echo "OPEN CASE NOT RUN"; }
s0=$(syl); cf; echo "after repair: $(ls $M | tr '\n' ' '), attributes: $(listattr $M/wt_victim 2>&1 | tr '\n' ' ')"
: > $D/md5; fill new 256; fill small 4
echo "new files: $(wc -l < $D/md5), df: $(df $M | tail -1)"; sync
touch $D/go-write; sleep 3; sync; touch $D/go-close; sleep 2; wait $HP; cat $D/h.out
echo "syslog since the repair:"; newsys $s0
if [ $R2 = req2 ]; then
	s1=$(syl); rm $M/keep; sync; cf -c; echo "syslog since the close (request 2):"; newsys $s1
else echo "request 2 step skipped"; fi
um; diskimage unregister $D/img-open > /dev/null 2>&1
mount -t bfs $D/img-open $M || { echo "REMOUNT FAILED"; exit 1; }
bad=$(md5sum -c $D/md5 2>/dev/null | grep -vc ': OK$'); echo "OPEN RESULT: $bad of $(wc -l < $D/md5) new files changed"
md5sum -c $D/md5 2>/dev/null | grep -v ': OK$' | head -5
for f in $(md5sum -c $D/md5 2>/dev/null | grep -v ': OK$' | cut -d: -f1 | head -3); do
	echo "$f: $(od -An -tx1 -v $f | tr -s ' ' '\n' | grep -c '^aa$') bytes of 0xaa"; done
cf -c; unmount $M; diskimage unregister $D/img-open > /dev/null 2>&1

# nothing open
for c in file attr dir; do
	mkimg $c || continue; s0=$(syl); cf
	if [ $R2 = req2 ]; then echo "same mount:"; cf -c; fi
	um; diskimage unregister $D/img-$c > /dev/null 2>&1; mount -t bfs $D/img-$c $M || { echo "REMOUNT FAILED"; continue; }
	echo "after a remount:"; cf -c; echo "syslog:"; newsys $s0; um; diskimage unregister $D/img-$c > /dev/null 2>&1
done
rm -f $D/img-* $D/v; echo "RT-END $L"
