#!/bin/sh
# tg.sh <runs> <seconds>: truncgrow on a fresh 600 MiB BFS image on /boot.
R=${1:-2}; T=${2:-55}; W=~/r7; I=$W/tg.img; M=/mnt/tg
mkdir -p $M
[ -x $W/truncgrow ] || gcc -O2 -Wall -o $W/truncgrow $W/truncgrow.c -lpthread 2>&1 || gcc -O2 -Wall -o $W/truncgrow $W/truncgrow.c 2>&1 || { echo "COMPILE FAILED"; exit 1; }
r=1
while [ $r -le $R ]; do
	echo "== run $r"
	rm -f $I; dd if=/dev/zero of=$I bs=1M count=600 2>/dev/null
	D=$(diskimage register $I 2>&1 | grep -o "/dev/disk/[^ ']*raw" | head -1)
	[ -n "$D" ] || { echo "REGISTER FAILED"; exit 1; }
	mkfs -t bfs -q $D tg > /dev/null 2>&1 || { echo "MKFS FAILED"; diskimage unregister $I; exit 1; }
	mount -t bfs $D $M || { echo "MOUNT FAILED"; diskimage unregister $I; exit 1; }
	$W/truncgrow $M $T
	checkfs -c $M 2>&1 | tr "\r" "\n" | grep -a "not allocated\|already set\|could be freed\|rror\|failed"
	unmount $M; echo "unmount rc $?"
	diskimage unregister $I > /dev/null 2>&1
	r=$((r+1))
done
rm -f $I
echo TG-END
