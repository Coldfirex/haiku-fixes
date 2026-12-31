#!/bin/bash
# syncrun.sh LABEL SECONDS: syncrace on a fresh FAT32 image; HUNG when it has not ended 120 s after its time. Log: ~/at/sy-LABEL.log
W=$HOME/at; M=$W/mnt; I=$W/fat.img; L=$1; S=$2
exec > $W/sy-$L.log 2>&1
rm -f $I; dd if=/dev/zero of=$I bs=1048576 count=600 2>/dev/null; mkfs -q -t fat -o "fat 32" $I FZ 2>&1 | tail -n 2; mkdir -p $M
mount -t fat $I $M; echo "mount $?"; df $M | grep -q fat.img || { echo "NOT MOUNTED"; echo AT-END; exit; }
mkdir $M/r; echo "== syncrace $S s $(date +%T)"; $W/syncrace $M/r $S 6 > $W/sr-$L.out 2>&1 & g=$!
t=0; while kill -0 $g 2>/dev/null; do sleep 5; t=$((t + 5))
	[ $t -gt $((S + 120)) ] && { echo "HUNG: syncrace has not ended after $t s; its last line: $(tail -n 1 $W/sr-$L.out)"; ps -a | grep '^syncrace'; echo AT-END; sync & exit; }; done
wait $g; echo "syncrace exit $? after $t s"; tail -n 7 $W/sr-$L.out
unmount $M; echo "unmount $?"; mount -t fat $I $M; echo "mount $?"; ls -la $M/r; unmount $M; echo "unmount $?"; echo AT-END
