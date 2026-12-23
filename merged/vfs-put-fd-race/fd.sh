# fd.sh <close|dup|poll|issue> <rounds>: forced unmounts of the scratch disk with an open file
DEV=/dev/disk/scsi/0/0/0/raw; M=/boot/home/mnt-fd; mkdir -p $M; df | grep -q scsi/0/0/0 && { echo REFUSED; exit 1; }
for r in $(seq 1 $2); do mkfs -t bfs -q -o 'block_size 2048' $DEV fdr > /dev/null 2>&1; mount -t bfs $DEV $M || { echo "NOMOUNT round $r"; break; }
echo "$1 round $r"; sync
if [ $1 = issue -o $1 = small ]; then [ $1 = small ] && COUNT=1; if true; then touch $M/on; for l in 1 2 3 4; do (n=0; while [ -e $M/on ]; do n=$((n+1)); dd if=/dev/zero of=$M/f$l.$((n%20)) bs=64k count=${COUNT:-32} 2>/dev/null; done) & done
(while [ -e $M/on ]; do echo a > $M/x1; mv $M/x1 $M/x2; rm -f $M/x2; done) 2>/dev/null & sleep 4; unmount -f $M; echo "unmount rc $?"; wait
fi; else ~/b105/fdrace $1 $M; fi
[ -e $M/on ] && { echo "STILL MOUNTED"; unmount -f $M; }; rm -rf $M/*
done; mount -t bfs $DEV $M && { checkfs -c $M > /boot/home/b105/ck.txt 2>&1; c=$?; tr "\r" "\n" < /boot/home/b105/ck.txt; echo "checkfs rc $c"; unmount $M; }; echo FDEND
