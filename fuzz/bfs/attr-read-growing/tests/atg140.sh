# atg140.sh: fresh BFS on the 4 GiB scratch disk, atg 3 x 60 s, checkfs -c
DEV=/dev/disk/scsi/0/0/0/raw; M=/mnt/atg; cd ~/b140/out; df | grep -q scsi/0/0/0 && { echo REFUSED; exit 1; }; mkdir -p $M
mkfs -t bfs -q $DEV atg > /dev/null 2>&1; mount -t bfs $DEV $M || { echo NOMOUNT; exit 1; }
for r in 1 2 3; do echo "round $r: $(./atg $M 60)"; done; unmount $M; mount -t bfs $DEV $M && { checkfs -c $M 2>&1 | tr "\r" "\n" | grep -v "nodes processed"; echo "checkfs rc ${PIPESTATUS[0]}"; unmount $M; }
echo ATGEND
