#!/bin/sh
# e2many.sh <label>: fill volumes with small block groups past the uninitialized ones, twice, compare all contents, rename during writes. Images in /boot/home/e2 only.
L=$1; D=/boot/home/e2; M=$D/mnt; I=$D/img.many; mkdir -p $D $M || exit 1; OK=0; WRONG=0
res() { [ "$2" = "$3" ] && { rv=CORRECT; OK=$((OK+1)); } || { rv=WRONG; WRONG=$((WRONG+1)); }; echo "RESULT $L $1: got $2, expected $3: $rv"; }
um() { for um_i in 1 2 3 4 5 6; do unmount $M && return 0; sleep 1; done; return 1; }
(cd $D && tar xzf ~/jr/img8.tgz) || exit 1
for t in n1 j1 gr j3 n4; do echo "--- $t"; cp $D/$t.img $I; mount -t ext2 $I $M || { echo MOUNT FAILED; exit 1; }
	perl ~/jr/e2t8.pl make $M && echo a > $M/ra || exit 1; sync; df $M | tail -8
	perl ~/jr/e2t8.pl fill $M $D/state && w=yes || w=no; res "$t filled twice, sizes right" $w yes; df $M | grep -i "free\|avail"
	perl ~/jr/e2t8.pl check $M $D/state > $D/o; tail -5 $D/o; res "$t contents" "$(tail -1 $D/o)" "40 of 40"
	truncate -s 0 $M/f1; grep -v "^1 " $D/state > $D/state2; perl ~/jr/e2t8.pl rename $M && w=yes || w=no; res "$t rename during writes" $w yes
	um || { echo UNMOUNT FAILED; exit 1; }; gzip -1 -c $I > ~/jr/e2after-many-$t.gz; mount -t ext2 $I $M || { echo MOUNT FAILED; exit 1; }
	perl ~/jr/e2t8.pl check $M $D/state2 > $D/o; tail -5 $D/o; res "$t contents after the next mount" "$(tail -1 $D/o)" "39 of 39"
	touch $M/ra && w=yes || w=no; res "$t writable after the next mount" $w yes; um || { echo UNMOUNT FAILED; exit 1; }; done
rm -f $I; echo "PANIC lines: $(cat /var/log/syslog.1 /var/log/syslog 2>/dev/null | grep -a -c PANIC)"; echo "SUMMARY $L: correct $OK, wrong $WRONG"; echo CKU2-END
