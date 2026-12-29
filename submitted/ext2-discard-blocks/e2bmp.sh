#!/bin/sh
# e2bmp.sh <label>: volumes whose metadata is marked as free must be read-only, valid ones writable. Images in /boot/home/e2 only.
L=$1; D=/boot/home/e2; M=$D/mnt; I=$D/img.bmp; mkdir -p $D $M || exit 1; OK=0; WRONG=0
res() { [ "$2" = "$3" ] && { rv=CORRECT; OK=$((OK+1)); } || { rv=WRONG; WRONG=$((WRONG+1)); }; echo "RESULT $L $1: got $2, expected $3: $rv"; }
um() { for um_i in 1 2 3 4 5 6; do unmount $M && return 0; sleep 1; done; return 1; }
P=$(cat /var/log/syslog.1 /var/log/syslog 2>/dev/null | grep -a -c PANIC)
tar xf ~/jr/bmp.tar -C $D || exit 1
for t in ok-ext4-1k ok-ext4-4k ok-ext2 ok-ext3 ok-noflex ok-32bit ok-grown ok-short ok-flex4 bad-noflex bad-flex; do echo "--- $t"
	gunzip -c $D/$t.img.gz > $I || exit 1; case $t in ok*) e=yes;; *) e=no;; esac
	mount -t ext2 $I $M || { echo MOUNT FAILED; exit 1; }
	mkdir $M/dir && w=yes || w=no; res "$t writable" $w $e
	if [ $w = yes ]; then
		n=0; for i in 1 2 3 4 5 6 7 8 9 10; do echo "$t $i" > $M/dir/f$i; dd if=/dev/zero bs=1024 count=300 2>/dev/null | tr '\0' "$((i % 10))" > $M/dir/b$i && n=$((n+1)); done; res "$t files written" $n 10
		md5sum $M/dir/* > $D/sums; um || { echo UNMOUNT FAILED; exit 1; }; gzip -1 -c $I > ~/jr/e2after-bmp-$t.gz
		mount -t ext2 $I $M || { echo MOUNT FAILED; exit 1; }; res "$t files right after the next mount" "$(md5sum -c $D/sums 2>/dev/null | grep -c ': OK')" 20
	fi
	um || { echo UNMOUNT FAILED; exit 1; }; done
rm -f $I; grep -a "marked as free" /var/log/syslog | tail -4 | cut -c1-160
echo "new PANIC lines: $(( $(cat /var/log/syslog.1 /var/log/syslog 2>/dev/null | grep -a -c PANIC) - P ))"; echo "SUMMARY $L: correct $OK, wrong $WRONG"; echo CKU2-END
