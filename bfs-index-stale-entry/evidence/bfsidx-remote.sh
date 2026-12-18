#!/bin/bash
# bfsidx-remote.sh prep|check <device> <label>: stale size index entry after a crash with the file open.
# prep: new BFS on the scratch disk, file f of 1234 bytes (closed: size index 1234), then open it, grow it to
#       1234+200000, sync, and keep it open (the caller resets the machine).
# check: after the restart and replay: query size==1234 (stale entry?), append + close, query again.
P=$1; DEV=$2; L=$3; M=/bfsidx
um() { for k in $(seq 1 30); do unmount $M 2>/dev/null && return 0; sleep 1; done; return 1; }
mp() { df | sed "s/\x1b\[[0-9;]*m//g" | awk -v d=$DEV '$NF==d {print p} {p=$1}' | head -1; }
if [ $P = prep ]; then
	rm -f ~/bfsidx-open.txt; m=$(mp); [ -n "$m" ] && unmount $m
	mkfs -t bfs -q $DEV BFSIDX > /dev/null 2>&1 || { echo "mkfs failed"; exit 1; }
	mkdir -p $M && mount -t bfs $DEV $M || { echo "mount failed"; exit 1; }
	head -c 1234 /dev/urandom > $M/f; sync
	echo "before: $(query -v $M 'size==1234' | sed "s,$M/,,")"
	nohup bash -c "exec 3>>$M/f; head -c 200000 /dev/urandom >&3; sync; echo grown to \$(stat -c %s $M/f), synced, still open > ~/bfsidx-open.txt; sleep 100000" > /dev/null 2>&1 < /dev/null &
	sleep 8; cat ~/bfsidx-open.txt; echo "PREP-DONE"; exit 0
fi
[ -n "$(mp)" ] || { mkdir -p $M; mount -t bfs $DEV $M 2>/dev/null || mount $DEV $M 2>/dev/null; }
M=$(mp); [ -n "$M" ] || { echo "NOT MOUNTED"; exit 1; }
echo "mounted at $M, size of f: $(stat -c %s $M/f)"
echo "after replay, size==1234: [$(query -v $M 'size==1234' | sed "s,$M/,,")]"
echo "after replay, size==$(stat -c %s $M/f): [$(query -v $M "size==$(stat -c %s $M/f)" | sed "s,$M/,,")]"
case $L in *2)
	ino=$(stat -c %i $M/f); rm $M/f; sync; echo abc > $M/g; sync
	echo "deleted f (inode $ino), new file g (inode $(stat -c %i $M/g), 4 bytes)"
	echo "after delete, size==1234: [$(query -v $M 'size==1234' | sed "s,$M/,,")]"
	echo "after delete, size==4: [$(query -v $M 'size==4' | sed "s,$M/,,")]";;
*)
head -c 1000 /dev/urandom >> $M/f; sync; n=$(stat -c %s $M/f)
echo "after append+close, size==1234: [$(query -v $M 'size==1234' | sed "s,$M/,,")]"
echo "after append+close, size==$n: [$(query -v $M "size==$n" | sed "s,$M/,,")]"
esac
grep -aE "Could not find value in index|stale index entry" /var/log/syslog | tail -4; echo "(syslog lines above can be from earlier rounds)"
checkfs -c $M > /var/shared_memory/ckidx.txt 2>&1; echo "checkfs exit $?"; tr "\r" "\n" < /var/shared_memory/ckidx.txt | grep -vE "^ *$|nodes processed"
um || echo "unmount failed"
echo "CHECK-DONE $L"
