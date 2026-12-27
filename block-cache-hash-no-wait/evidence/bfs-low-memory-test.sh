#!/bin/bash
# bcx-remote.sh pft|bht: block cache tests on image files, with memory really low (all but 40 MB taken).
# pft: FAT metadata prefetch (test kernel recycles FAT blocks always). bht: block hash table grows and shrinks, most resizes fail.
T=$1; W=~/bcx; L=$W/bcx.log; M=/bcxm; I=$W/$T.img; exec > $L 2>&1; bad=0
F() { echo "FAIL $*"; bad=$((bad+1)); }; P() { echo "PASS $*"; }
um() { local k; for k in $(seq 1 60); do unmount $M 2>/dev/null && return 0; sleep 1; done; F "$1: unmount"; ck; echo "programs that crashed: $(boot | grep -a "entered the debugger" | sed "s,.*Thread [0-9]* of ,," | cut -c1-60 | sort | uniq -c | tr "\n" ";")"; echo "BCX-END bad $bad"; exit 1; }
ck() { checkfs -c $M > $W/ck.txt 2>&1; c=$?; echo "checkfs exit $c"; tr '\r' '\n' < $W/ck.txt | grep -vE '^ *$|nodes processed' | tail -n 30; }
lst() { (cd $M && find . -type f -print0 | sort -z | xargs -0 md5sum) > $1 2>&1; }
sums() { (cd $M && find . -type f -print0 | sort -z | xargs -0 md5sum 2>&1 | md5sum | cut -c1-32); }
fr() { sysinfo 2>/dev/null | grep -aoE "[0-9]+ bytes free" | head -1 | awk '{print int($1/1048576)}'; }
boot() { cat /var/log/syslog.old /var/log/syslog 2>/dev/null | awk '/Welcome to kernel debugger output/{n=0} {a[n++]=$0} END{for(i=0;i<n;i++)print a[i]}'; }
low() { boot | grep -aEc "low resource (pages|memory):"; }
hog() { ~/bcx/memhog 3 $1 > ~/bcx/hog.out 2>&1 & v=$!; }
wmin() { while kill -0 $v 2>/dev/null; do sleep 1; done; m=$(sed -n 's/^memhog: lowest free MB //p' ~/bcx/hog.out); [ -n "$m" ] || m="unknown, memhog was killed"; }
mkdir -p ~/config/settings/system/debug_server; echo "default_action kill" > ~/config/settings/system/debug_server/settings	# close crashed programs, don't ask
(while [ ! -e $W/sshw.stop ]; do sleep 10; ps > $W/ps.out 2>/dev/null && [ -s $W/ps.out ] && ! grep -q "bin/sshd -D" $W/ps.out && { echo "sshd restarted $(date +%T)"; nohup /boot/system/bin/sshd -D > /dev/null 2>&1 < /dev/null & }; done) &
[ -x $W/memhog ] || gcc -D_DEFAULT_SOURCE -O1 -o $W/memhog $W/memhog.c || { F memhog; echo "BCX-END bad $bad"; exit 1; }
echo "kernel $(md5sum < /boot/system/kernel_x86_64 | cut -c1-8) test $T free $(fr) MB"; mkdir -p $M; rm -f "$I"
echo "first use of all memory: $(~/bcx/memhog 24 420)"; echo "again: $(~/bcx/memhog 3 40)"
if [ $T = pft ]; then dd if=/dev/zero of=$I bs=1M count=500 2>/dev/null; mkfs -t fat -q $I PFT || { F mkfs; echo "BCX-END bad $bad"; exit 1; }
	mount -t fat $I $M || { F mount; echo "BCX-END bad $bad"; exit 1; }
	for d in $(seq 1 40); do mkdir -p $M/dir$d; for f in $(seq 1 60); do echo "content of file $f in directory $d" > "$M/dir$d/a rather long file name number $f.txt"; done; done
	for d in 1 2 3 4; do head -c 9000000 /dev/urandom > $M/big$d; done; sync; s=$(sums); n=$(find $M -type f | wc -l); echo "files $n sum $s"; [ $n = 2404 ] && P "files written" || F "files written: $n"
	for r in 1 2 3 4 5; do um "round $r"; mount -t fat $I $M || { F "mount $r"; break; }; s2=$(sums); n2=$(find $M -type f | wc -l); [ "$s2 $n2" = "$s $n" ] && P "round $r same contents" || F "round $r: $n2 files, sum $s2"
		mkdir $M/new$r; for f in $(seq 1 100); do echo $r $f > "$M/new$r/another long file name $f"; done; rm -r $M/new$r && P "round $r create and delete" || F "round $r delete"; done
	for r in 1 2 3 4 5 6; do b=$(low); hog 40; sleep 4; e=$((SECONDS+34)); k=0; w=0; (wmin; echo "low memory round $r: lowest free MB $m") & j=$!
		while [ $SECONDS -lt $e ]; do um "low $r"; mount -t fat $I $M || { F "low memory mount $r"; break 2; }; k=$((k+1)); [ "$(sums)" = "$s" ] || w=$((w+1)); done; wait $j; wait $v
		[ $w = 0 ] && P "low memory round $r: $k mounts, same contents, low resource lines $(( $(low) - b ))" || F "low memory round $r: $w of $k wrong"; done
	um end; sleep 3; echo "PFTEST lines $(boot | grep -c PFTEST), with shared buffers $(boot | grep PFTEST | grep blocks, | grep -vc ' 0 share')"; boot | grep "PFTEST prefetch" | tail -n 1 | sed 's/.*PFTEST/PFTEST/'; boot | grep "PFTEST stopped" | tail -n 2 | sed 's/.*PFTEST/PFTEST/'
else dd if=/dev/zero of=$I bs=1M count=400 2>/dev/null; mkfs -t bfs -q $I BHT || { F mkfs; echo "BCX-END bad $bad"; exit 1; }
	mount -t bfs $I $M || { F mount; echo "BCX-END bad $bad"; exit 1; }
	for d in $(seq 1 10); do mkdir -p $M/d$d; for f in $(seq 1 800); do echo "$d $f" > $M/d$d/$f; done; done; sync; s=$(sums); echo "files $(find $M -type f | wc -l) sum $s"; lst $W/l0
	for r in 1 2 3 4 5 6 7 8; do um "round $r"; mount -t bfs $I $M || { F "mount $r"; break; }; ls -lR $M > /dev/null; sleep 12; b=$(low)
		hog 45; (wmin; echo "round $r: lowest free MB $m") & j=$!; sleep 8; e=$((SECONDS+34)); mkdir -p $M/x$r || { sleep 1; mkdir -p $M/x$r; }; f=0
		while [ $SECONDS -lt $e ]; do f=$((f+1)); echo $f > $M/x$r/$f; [ $((f % 200)) = 0 ] && ls -lR $M > /dev/null; done; wait $j; wait $v; [ $(ls $M/x$r | wc -l) = $f ] && P "round $r: $f files made, low resource lines $(( $(low) - b ))" || F "round $r: files made"
		rm -r $M/x$r; s2=$(sums); [ "$s2" = "$s" ] && P "round $r same contents" || { F "round $r: sum $s2"; lst $W/l1; diff $W/l0 $W/l1 | head -20; diff $W/l0 $W/l1 | grep -c '^[<>]'; }; sync; done
	checkfs -c $M > $W/ck.txt 2>&1; c=$?; tr '\r' '\n' < $W/ck.txt | grep -vE '^ *$|nodes processed' | tail -n 25; [ $c = 0 ] && P "checkfs exit 0" || F "checkfs exit $c"; um end; sleep 3
	echo "BHTEST lines $(boot | grep -c BHTEST), by the low resource manager $(boot | grep BHTEST | grep -c 'low manager 1')"; boot | grep BHTEST | grep 'low manager 1' | sed 's/.*BHTEST/BHTEST/' | tail -n 4; boot | grep BHTEST | sed 's/.*BHTEST/BHTEST/' | tail -n 2
fi
echo "programs that crashed: $(boot | grep -a "entered the debugger" | sed 's/.*Thread [0-9]* of //' | cut -c1-60 | sort | uniq -c | tr '\n' ';')"
echo "low resource lines $(low); panics $(boot | grep -ciE 'PANIC|ASSERT F')"; echo "BCX-END bad $bad"
