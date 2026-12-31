#!/bin/bash
# fz.sh: FAT32 image file: growrace, then files with normal and nearly full memory. Log: ~/at/fz.log
W=$HOME/at; M=$W/mnt; I=$W/fat.img
rm -f "${W:?}/fz.end" "${W:?}/guard.log"
exec > $W/fz.log 2>&1
(while sleep 20; do
	[ -f $W/fz.end ] && break
	ps | grep -q "[s]shd -D" || { echo "guard: sshd was gone, started again" >> $W/guard.log; /boot/system/bin/sshd; }
done) > /dev/null 2>&1 < /dev/null &
finish() { touch $W/fz.end; echo AT-END; exit; }
mnt() { mount -t fat $I $M; echo "mount $?"; df $M | grep -q fat.img || { echo "NOT MOUNTED"; finish; }; }
dd if=/dev/zero of=$I bs=1048576 count=600 2>/dev/null; mkfs -q -t fat -o "fat 32" $I FZ 2>&1 | tail -n 2; mkdir -p $M; mnt
echo "== growrace $(date +%T)"; tr '\0' '\125' < /dev/zero | dd of=$M/old bs=1048576 count=560 iflag=fullblock 2>&1 | tail -n 1; sync; od -An -tx1 -N4 $M/old; rm $M/old; sync
mkdir $M/r; $W/growrace $M/r 600 6; echo "growrace exit $?"; unmount $M; echo "unmount $?"; mnt; rm -r $M/r; echo "== normal memory $(date +%T)"
$W/fatstress $M 300 6 n; sync
for r in 1 2; do
	echo "== low memory $r $(date +%T)"; $W/memhog 3 625 250 > $W/hog.out 2>&1 & h=$!
	sleep 12; $W/fatstress $M 600 6 l$r; wait $h; cat $W/hog.out; sync
done
echo "== $(date +%T) all files, still mounted"; $W/fatstress -v $M; sync; unmount $M; echo "unmount $?"
mnt; echo "== $(date +%T) all files after mounting again"; $W/fatstress -v $M; unmount $M; echo "unmount $?"; sync
gzip -1 < $I > $W/fat.img.gz; ls -la $W/fat.img.gz; cat $W/guard.log 2>/dev/null; finish
