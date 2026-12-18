# trunc131.sh (= hf image-io-deadlock/trunc.sh, paths for ~/b131) <rounds>: an image file is cut while its volume is mounted and in use; the system must go on (I/O errors are fine)
cd ~/b131; O=/mnt/trO; DEV=/dev/disk/scsi/0/0/0/raw; df | grep -q scsi/0/0/0 && { echo REFUSED; exit 1; }; [ -x frag ] || { echo "NO FRAG, REFUSED"; exit 1; }
mkdir -p $O /mnt/trI; mkfs -t bfs -q -o "block_size 2048" $DEV trO > /dev/null 2>&1; mount -t bfs $DEV $O || exit 1
for r in $(seq 1 $1); do I=$O/f$r/target; M=/mnt/trI/$r; mkdir -p $O/f$r $M; ./frag $O/f$r 8192 > /dev/null 2>&1; mkfs -t bfs -q -o "block_size 2048" $I in$r > /dev/null 2>&1; diskimage unregister $I > /dev/null 2>&1
	mount -t bfs $I $M || { echo "round $r: no mount"; continue; }; for i in 1 2 3 4; do (for k in $(seq 1 12); do yes "r$r $i $k" | head -c 1500000 > $M/x$i.$k; cat $M/x$i.$k > /dev/null; done) 2>/dev/null & done; sleep $((r % 3)); case $((r % 2)) in 0) : > $I;; 1) truncate -s 3000000 $I;; esac
	wait; sync; sleep 3; echo alive > $O/ok$r; sync; a=$(cat $O/ok$r); u=no; for n in 1 2 3 4 5; do unmount $M 2>/dev/null && { u=yes; break; }; sleep 2; done; echo "round $r: size now $(stat -c %s $I), outer volume $a, inner unmounted $u"; done
for f in $O/f*/target; do diskimage unregister $f > /dev/null 2>&1; done; for k in $(seq 1 30); do unmount $O 2>/dev/null && break; sleep 2; done; echo "outer unmounted: $(df | grep -c scsi/0/0/0) left mounted"; mount -t bfs $DEV $O && { checkfs -c $O 2>&1 | tr "\r" "\n" | grep -v "nodes processed"; echo "outer checkfs rc ${PIPESTATUS[0]}"; unmount $O; }
echo TRUNCEND
