#!/bin/sh
# e2err.sh <label>: unmount an ext2 volume whose last changes cannot be written. The image is on a small full BFS volume and gets truncated while mounted, so writes to it fail. Images in /boot/home/e2 only.
L=$1; D=/boot/home/e2; M=$D/mnt; H=$D/host; I=$H/img; mkdir -p $D $M $H || exit 1; OK=0; WRONG=0
res() { [ "$2" = "$3" ] && { rv=CORRECT; OK=$((OK+1)); } || { rv=WRONG; WRONG=$((WRONG+1)); }; echo "RESULT $L $1: got $2, expected $3: $rv"; }
# lim <command...>: run it for at most 90 s, sets lim_rc
lim() { rm -f $D/lim.rc; ( "$@"; echo $? > $D/lim.rc ) & lim_i=0; while [ ! -s $D/lim.rc ]; do lim_i=$((lim_i+1)); [ $lim_i -gt 90 ] && { echo "HUNG: $*"; exit 1; }; sleep 1; done; lim_rc=$(cat $D/lim.rc); echo "rc $lim_rc: $*"; }
lost() { cat /var/log/syslog.1 /var/log/syslog 2>/dev/null | grep -a -c "last changes are lost"; }
(cd $D && tar xzf ~/jr/uninit.tgz) || exit 1
for t in ua ub; do for v in direct sync mkdir; do echo "--- $t, $v"; HI=$D/host-$t-$v.img; I=$H/img-$t-$v
	S=$(stat -c %s $D/$t.img); rm -f $HI; dd if=/dev/zero of=$HI bs=1048576 count=$((S / 1048576 + 24)) 2>/dev/null
	mkfs -q -t bfs $HI e2host > /dev/null 2>&1 || { echo MKFS FAILED; exit 1; }
	mount -t bfs $HI $H || { echo HOST MOUNT FAILED; exit 1; }
	cp $D/$t.img $I && sync && mount -t ext2 $I $M || { echo MOUNT FAILED; exit 1; }
	# The blocks that the new files need must be in memory before the image is cut.
	i=0; while [ $i -lt 80 ]; do i=$((i+1)); echo "old $i" > $M/o$i; done; mkdir $M/olddir; sync
	i=20; while [ $i -lt 80 ]; do i=$((i+1)); rm $M/o$i; done; rmdir $M/olddir; ls -l $M > /dev/null; sync; sleep 1
	truncate -s 4096 $I || { echo TRUNCATE FAILED; exit 1; }
	dd if=/dev/zero of=$H/fill bs=65536 2>/dev/null; dd if=/dev/zero of=$H/fill2 bs=2048 2>/dev/null
	dd if=/dev/zero of=$I bs=4096 seek=2000 count=1 conv=notrunc 2>/dev/null; res "$t $v: writing to the image fails" $(( $? != 0 )) 1
	c=0; i=0; [ $v = mkdir ] && { i=20; mkdir $M/newdir && c=1; }; while [ $i -lt 20 ]; do i=$((i+1)); echo "new $i" 2>/dev/null > $M/n$i && c=$((c+1)); done; echo "files or folders made: $c"; res "$t $v: some changes are pending" $((c > 0)) 1
	b=$(lost); [ $v = sync ] && lim sync
	lim unmount $M; [ $lim_rc = 0 ] || { lim unmount -f $M; }
	res "$t $v: unmounted after at most two tries" $lim_rc 0
	sleep 3; echo "log lines about lost changes: $(( $(lost) - b ))"; res "$t $v: the changed code ran" $(( $(lost) > b )) 1
	lim unmount $H; res "$t $v: host volume unmounted" $lim_rc 0; rm -f $HI
done; done
cp $D/ua.img $D/img.err; mount -t ext2 $D/img.err $M && echo ok > $M/x && unmount $M && mount -t ext2 $D/img.err $M; res "a good image works afterwards" "$(cat $M/x 2>&1)" ok; unmount $M
rm -f $D/host-*.img $D/img.err; echo "SUMMARY $L: correct $OK, wrong $WRONG"; echo CKU2-END
