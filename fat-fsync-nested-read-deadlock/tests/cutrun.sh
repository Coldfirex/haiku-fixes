#!/bin/bash
# cutrun.sh LABEL PROGRAM SECONDS SYNCMODE: PROGRAM (cutsync or syncrace) on a fresh FAT32 image, op_sync_mode SYNCMODE; HUNG when not ended 120 s after its time. Log: ~/at/cr-LABEL.log
W=$HOME/at; M=$W/mnt; I=$W/fat.img; L=$1; R=$2; S=$3; D=$HOME/config/settings/kernel/drivers
exec > $W/cr-$L.log 2>&1
mkdir -p $D; if [ "$4" = 2 ]; then echo "op_sync_mode 2" > $D/dos; else rm -f $D/dos; fi; echo "settings: $(cat $D/dos 2>/dev/null)"
unreg() { local i; for i in $(diskimage list | grep '/at/fat\.img ' | awk '{print $1}'); do diskimage unregister $i; done; [ "$(diskimage list | grep -c '/at/fat\.img ')" = 0 ] || { echo "NOT MOUNTED: old image still registered"; echo AT-END; exit; }; }	# mkfs leaves the image registered; a new file of the same name would then not be used
unreg; rm -f $I; dd if=/dev/zero of=$I bs=1048576 count=600 2>/dev/null; mkfs -q -t fat -o "fat 32" $I FZ 2>&1 | tail -n 2; mkdir -p $M
mount -t fat $I $M; echo "mount $?"; df $M | grep -q fat.img || { echo "NOT MOUNTED"; echo AT-END; exit; }
mkdir $M/r; echo "== $R $S s $(date +%T)"; $W/$R $M/r $S 6 > $W/sr-$L.out 2>&1 & g=$!
t=0; while kill -0 $g 2>/dev/null; do sleep 5; t=$((t + 5))
	[ $t -gt $((S + 120)) ] && { echo "HUNG: $R has not ended after $t s; its last line: $(tail -n 1 $W/sr-$L.out)"; ps -a | grep "^$R"; echo AT-END; sync & exit; }; done
wait $g; echo "$R exit $? after $t s"; tail -n 7 $W/sr-$L.out
sums() { (cd $M/r && md5sum *); }; a=$(sums)
unmount $M; echo "unmount $?"; mount -t fat $I $M; echo "mount $?"; ls -la $M/r; b=$(sums); echo "$b"; [ -n "$b" ] && [ "$a" = "$b" ] && echo "same contents after mounting again: $(echo "$b" | wc -l) files" || { echo "BAD: contents differ after mounting again, before:"; echo "$a"; }; unmount $M; echo "unmount $?"; rm -f $D/dos; echo AT-END
