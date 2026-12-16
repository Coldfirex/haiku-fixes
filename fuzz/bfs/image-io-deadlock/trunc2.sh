# trunc2.sh <rounds>: as trunc.sh, but little enough written that nobody waits for the modified page quota: an image file is cut while its volume is mounted and in use; the system must go on (I/O errors are fine)
cd ~/b64/t; O=/mnt/trO; DEV=/dev/disk/scsi/0/0/0/raw; df | grep -q scsi/0/0/0 && { echo REFUSED; exit 1; }; gcc -O2 -o frag ~/b64/w65f/frag.c || exit 1
mkdir -p $O /mnt/trI; mkfs -t bfs -q -o "block_size 2048" $DEV trO > /dev/null 2>&1; mount -t bfs $DEV $O || exit 1
for r in $(seq 1 $1); do I=$O/f$r/target; M=/mnt/trI/$r; mkdir -p $O/f$r $M; ./frag $O/f$r 8192 > /dev/null 2>&1; mkfs -t bfs -q -o "block_size 2048" $I in$r > /dev/null 2>&1; diskimage unregister $I > /dev/null 2>&1
	mount -t bfs $I $M || { echo "round $r: no mount"; continue; }; for i in 1 2; do (for k in 1 2 3; do yes "r$r $i $k" | head -c 1000000 > $M/x$i.$k; cat $M/x$i.$k > /dev/null; done) 2>/dev/null & done; sleep 0.$((r % 4 * 2)); case $((r % 2)) in 0) : > $I;; 1) truncate -s 3000000 $I;; esac
	wait; sync; sleep 3; echo alive > $O/ok$r; sync; a=$(cat $O/ok$r); u=no; for n in 1 2 3 4 5; do unmount $M 2>/dev/null && { u=yes; break; }; sleep 2; done; echo "round $r: size now $(stat -c %s $I), outer volume $a, inner unmounted $u"; done
echo TRUNCEND
