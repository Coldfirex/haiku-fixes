#!/bin/sh
# e2nj.sh <label>: without a journal: changes made shortly after a sync must be there after an unmount and a new mount, and further syncs without changes must not write. Images in /boot/home/e2 only.
L=$1; D=/boot/home/e2; M=$D/mnt; I=$D/img.nj; mkdir -p $D $M || exit 1; OK=0; WRONG=0
res() { [ "$2" = "$3" ] && { rv=CORRECT; OK=$((OK+1)); } || { rv=WRONG; WRONG=$((WRONG+1)); }; echo "RESULT $L $1: got $2, expected $3: $rv"; }
um() { for um_i in 1 2 3 4 5 6; do unmount $M && return 0; sleep 1; done; return 1; }
mnt() { mount -t ext2 $I $M || { echo MOUNT FAILED; exit 1; }; }
(cd $D && tar xzf ~/jr/img8.tgz) || exit 1
for t in n1 n4; do for n in 1 20 183; do echo "--- $t, $n files after the sync"; cp $D/$t.img $I; mnt
	echo start > $M/keep; sync
	i=0; while [ $i -lt $n ]; do i=$((i+1)); echo "file $i" > $M/f$i; done
	um || { echo UNMOUNT FAILED; exit 1; }; [ $n = 20 ] && gzip -1 -c $I > ~/jr/e2after-nj-$t.gz
	mnt; c=0; i=0; while [ $i -lt $n ]; do i=$((i+1)); [ "$(cat $M/f$i 2>/dev/null)" = "file $i" ] && c=$((c+1)); done
	res "$t files after the next mount" $c $n; res "$t older file" "$(cat $M/keep 2>&1)" start; um || { echo UNMOUNT FAILED; exit 1; }; done
	echo "--- $t, two syncs around the changes, then idle"; cp $D/$t.img $I; mnt; echo a > $M/a; sync; echo b > $M/b; sync; sleep 6; sync; sleep 1
	s1=$(cksum < $I); m1=$(stat -c %Y $I); sleep 2; sync; sleep 1; sync; sleep 1; m2=$(stat -c %Y $I)
	res "$t image not written by idle syncs" $((m2 - m1)) 0; res "$t image unchanged by them" "$(cksum < $I)" "$s1"
	echo c > $M/c; um || { echo UNMOUNT FAILED; exit 1; }; mnt; res "$t all three files" "$(cat $M/a $M/b $M/c 2>&1 | tr -d '\n')" abc; um || { echo UNMOUNT FAILED; exit 1; }
done
rm -f $I; echo "PANIC lines: $(cat /var/log/syslog.1 /var/log/syslog 2>/dev/null | grep -a -c PANIC)"; echo "SUMMARY $L: correct $OK, wrong $WRONG"; echo CKU2-END
