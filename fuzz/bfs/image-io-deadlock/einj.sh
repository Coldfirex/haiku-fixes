# einj.sh: image file in 16384 pieces on the scratch disk; reads of it fail now and then: every read must end, with right data or an error
cd ~/w65; D=/mnt/zimg; M=/mnt/inner; DEV=/dev/disk/scsi/0/0/0/raw; df | grep -q scsi/0/0/0 && { echo REFUSED; exit 1; }; gcc -O2 -o frag frag.c
mkfs -t bfs -q -o "block_size 2048" $DEV zimg > /dev/null 2>&1; mkdir -p $D $M; mount -t bfs $DEV $D && mkdir $D/f && ./frag $D/f 16384 > /dev/null 2>&1; I=$D/f/target; mkfs -t bfs -q -o "block_size 2048" $I inner > /dev/null 2>&1; diskimage unregister $I > /dev/null 2>&1
for a in 1 2 3 4 5; do mount -t bfs $I $M && break; done; for i in 1 2 3 4; do yes "file $i" | head -c 8000000 > $M/x$i; done; sync
ok=0; err=0; wrong=0; for r in $(seq 1 60); do for u in 1 2 3 4 5 6; do unmount $M 2>/dev/null && break; sleep 1; done; n=0; until mount -t bfs $I $M 2>/dev/null; do n=$((n+1)); [ $n -gt 30 ] && { echo "no mount in 30 tries"; break; }; done
	for i in 1 2 3 4; do (dd if=$M/x$i of=/tmp/y$i bs=1M 2>/dev/null; echo $? > /tmp/rc$i) & done; wait
	for i in 1 2 3 4; do if [ $(cat /tmp/rc$i) = 0 ]; then yes "file $i" | head -c 8000000 | cmp -s - /tmp/y$i && ok=$((ok+1)) || wrong=$((wrong+1)); else err=$((err+1)); fi; done; [ $((r % 10)) = 0 ] && echo "round $r: right $ok, read errors $err, WRONG DATA $wrong"; done
for u in 1 2 3 4 5 6 7 8; do unmount $M 2>/dev/null && { echo "inner unmounted"; break; }; sleep 2; done; for u in 1 2 3 4 5 6 7 8; do unmount $D 2>/dev/null && { echo "outer unmounted"; break; }; sleep 2; done; echo "injected lines $(grep -a -c EINJECT /var/log/syslog)"; echo EINJEND
