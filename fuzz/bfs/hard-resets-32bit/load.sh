# load.sh <round>: mount (replays the log after a reset), checkfs, then load until the reset
DEV=/dev/disk/scsi/0/0/0/raw; M=/mnt/cr; df | grep -q scsi/0/0/0 && { echo REFUSED; exit 1; }; mkdir -p $M
[ $1 = 0 ] && mkfs -t bfs -q -o 'block_size 2048' $DEV cr > /dev/null 2>&1
mount -t bfs $DEV $M || { echo "round $1: DOES NOT MOUNT"; exit 1; }; sh ~/b64/b96/cf.sh $M "round $1"; [ $1 = last ] && { unmount $M; exit 0; }
cd $M; for s in filerace rename dentry metamix; do (nohup stress-ng --$s 1 -t 60 --temp-path $M > /dev/null 2>&1 &); done; echo LOADED
