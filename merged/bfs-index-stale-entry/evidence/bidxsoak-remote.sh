#!/bin/bash
# bidxsoak-remote.sh start|check <device> <label>
# start: new BFS on <device> (first round only, label ending in 1), stress-ng file stressors on it in the
#        background for 10 minutes; the caller hard-resets the machine in the middle.
# check: after the restart and replay: stale size index entries (files found under a size they do not have),
#        checkfs -c of the mounted volume, full output.
P=$1; DEV=$2; L=$3; M=/bidxsoak
mp() { df | sed "s/\x1b\[[0-9;]*m//g" | awk -v d=$DEV '$NF==d {print p} {p=$1}' | head -1; }
if [ $P = start ]; then
	m=$(mp); case $L in *1) [ -n "$m" ] && unmount $m; mkfs -t bfs -q $DEV BIDXSOAK > /dev/null 2>&1 || { echo "mkfs failed"; exit 1; }; m=;; esac
	[ -n "$m" ] || { mkdir -p $M && mount -t bfs $DEV $M || { echo "mount failed"; exit 1; }; m=$M; }
	mkdir -p $m/s; cd $m/s || exit 1
	nohup stress-ng --hdd 2 --hdd-bytes 64m --dir 1 --rename 1 --open 1 --fallocate 1 --fallocate-bytes 32m \
		--timeout 600 --metrics-brief > ~/bidxsoak-$L.log 2>&1 < /dev/null &
	sleep 5; echo "stress-ng started on $m (pid $!)"; echo "START-DONE"; exit 0
fi
m=$(mp); [ -n "$m" ] || { mkdir -p $M; mount -t bfs $DEV $M || { echo "NOT MOUNTED"; exit 1; }; m=$M; }
echo "mounted at $m"
# every regular file must be found by a size query for its own size, and no query may return a file of another size
bad=0; n=0
for f in $(find $m -type f 2>/dev/null | head -300); do s=$(stat -c %s "$f" 2>/dev/null) || continue; n=$((n+1))
	query -v $m "size==$s" | grep -qxF "$f" || { echo "NOT FOUND under its size: $f ($s)"; bad=$((bad+1)); }; done
for s in $(find $m -type f -exec stat -c %s {} + 2>/dev/null | sort -u | head -50); do
	for f in $(query -v $m "size==$s"); do t=$(stat -c %s "$f" 2>/dev/null) || { echo "QUERY RETURNS A MISSING FILE: $f"; bad=$((bad+1)); continue; }
		[ "$t" = "$s" ] || { echo "WRONG SIZE: $f is $t, found under $s"; bad=$((bad+1)); }; done; done
echo "files checked: $n, index problems: $bad"
grep -aE "Could not find value in index|stale index entry" /var/log/syslog | sort | uniq -c | sort -rn | head -4
checkfs -c $m > /var/shared_memory/ckbs.txt 2>&1; echo "checkfs exit $?"; tr "\r" "\n" < /var/shared_memory/ckbs.txt | grep -vE "^ *$|nodes processed"
echo "CHECK-DONE $L"
