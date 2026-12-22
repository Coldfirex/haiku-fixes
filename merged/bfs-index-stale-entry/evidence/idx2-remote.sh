#!/bin/bash
# idx2-remote.sh prep|check <device> <label> [<files> <crash>]: stale size index entry after a crash with the file open
# (bfs-index-stale-entry, #1614), with the walk timed.
# prep: new BFS on <device>, <files> small files first (mkfiles; every one is in the size index), then file f of 1234
#       bytes (closed: size index 1234); open it, grow it to 1234+200000, sync, keep it open. crash = "poke": reset the
#       machine with hreset (port 0xcf9, no sync) 5 s later; "host": the caller resets it.
# check: after the restart and replay: query size==1234 (stale entry?); round *2 deletes f and creates g; otherwise
#       append + close (timed: this update walks the size index when the entry is stale), a second append + close
#       (timed, no walk), query again. checkfs.
P=$1; DEV=$2; L=$3; NF=${4:-0}; CR=${5:-host}; M=/bfsidx; X=~/idx
um() { for k in $(seq 1 30); do unmount $M 2>/dev/null && return 0; sleep 1; done; return 1; }
mp() { df | sed "s/\x1b\[[0-9;]*m//g" | awk -v d=$DEV '$NF==d {print p} {p=$1}' | head -1; }
ms() { echo $(( ($(date +%s%N) - $1) / 1000000 )); }
case $(df /boot | grep -o '/dev/disk[^ ]*') in $DEV|${DEV%raw}*) echo "that is the boot disk"; exit 1;; esac
if [ $P = prep ]; then
	rm -f ~/bfsidx-open.txt; m=$(mp); [ -n "$m" ] && unmount $m
	mkfs -t bfs -q $DEV BFSIDX > /dev/null 2>&1 || { echo "mkfs failed"; exit 1; }
	mkdir -p $M && mount -t bfs $DEV $M || { echo "mount failed"; exit 1; }
	if [ $NF -gt 0 ]; then t=$(date +%s%N); mkdir $M/many && $X/mkfiles $M/many $NF || { echo "mkfiles failed"; exit 1; }; sync
		echo "$NF files made in $(ms $t) ms; size index entries for size==42: $(query -v $M 'size==42' | grep -c .)"; fi
	head -c 1234 /dev/urandom > $M/f; sync
	echo "before: $(query -v $M 'size==1234' | sed "s,$M/,,")"
	nohup bash -c "exec 3>>$M/f; head -c 200000 /dev/urandom >&3; sync; echo grown to \$(stat -c %s $M/f), synced, still open > ~/bfsidx-open.txt; sleep 100000" > /dev/null 2>&1 < /dev/null &
	sleep 8; cat ~/bfsidx-open.txt; echo "PREP-DONE"
	[ $CR = poke ] && { nohup bash -c "sleep 5; $X/hreset --really" > /dev/null 2>&1 < /dev/null & echo "hard reset in 5 s"; }
	exit 0
fi
[ -n "$(mp)" ] || { mkdir -p $M; mount -t bfs $DEV $M 2>/dev/null || mount $DEV $M 2>/dev/null; }
M=$(mp); [ -n "$M" ] || { echo "NOT MOUNTED"; exit 1; }
echo "mounted at $M, size of f: $(stat -c %s $M/f), uptime $(uptime | sed 's/.*up/up/')"
echo "after replay, size==1234: [$(query -v $M 'size==1234' | sed "s,$M/,,")]"
echo "after replay, size==$(stat -c %s $M/f): [$(query -v $M "size==$(stat -c %s $M/f)" | sed "s,$M/,,")]"
case $L in *2)
	ino=$(stat -c %i $M/f); t=$(date +%s%N); rm $M/f; sync; echo "delete f + sync: $(ms $t) ms"; echo abc > $M/g; sync
	echo "deleted f (inode $ino), new file g (inode $(stat -c %i $M/g), 4 bytes)"
	echo "after delete, size==1234: [$(query -v $M 'size==1234' | sed "s,$M/,,")]"
	echo "after delete, size==4: [$(query -v $M 'size==4' | sed "s,$M/,,")]";;
*)
t=$(date +%s%N); head -c 1000 /dev/urandom >> $M/f; echo "first append+close after the crash: $(ms $t) ms"; sync
t=$(date +%s%N); head -c 1000 /dev/urandom >> $M/f; echo "second append+close: $(ms $t) ms"; sync; n=$(stat -c %s $M/f)
echo "after append+close, size==1234: [$(query -v $M 'size==1234' | sed "s,$M/,,")]"
echo "after append+close, size==$n: [$(query -v $M "size==$n" | sed "s,$M/,,")]"
esac
grep -aE "Could not find value in index|stale index entry|Could not walk" /var/log/syslog | tail -4; echo "(syslog lines above can be from earlier rounds)"
checkfs -c $M > /var/shared_memory/ckidx.txt 2>&1; echo "checkfs exit $?"; tr "\r" "\n" < /var/shared_memory/ckidx.txt | grep -vE "^ *$|nodes processed"
um || echo "unmount failed"
echo "CHECK-DONE $L"
