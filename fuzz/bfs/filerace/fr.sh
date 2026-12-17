# fr.sh <runs>: stress-ng filerace on a fresh 4 GB BFS volume, checkfs after every run
DEV=/dev/disk/scsi/0/0/0/raw; M=/mnt/fr; df | grep -q scsi/0/0/0 && { echo REFUSED; exit 1; }; mkdir -p $M; mkfs -t bfs -q -o 'block_size 2048' $DEV fr > /dev/null 2>&1; mount -t bfs $DEV $M || exit 1
for r in $(seq 1 $1); do cd $M; stress-ng --filerace 2 -t 60 --temp-path $M 2>&1 | grep -a "successful\|unsucc" | cut -c1-100; cd /; sh ~/b64/b100/cf.sh $M "filerace $r"; done; unmount $M; echo FREND
