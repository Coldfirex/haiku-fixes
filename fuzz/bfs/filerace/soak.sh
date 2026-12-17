# soak.sh: four file system stressors on a small BFS volume, then checkfs
DEV=/dev/disk/scsi/0/0/0/raw; M=/mnt/sk; df | grep -q scsi/0/0/0 && { echo REFUSED; exit 1; }; mkdir -p $M; X=$(which stress-ng) || { echo "no stress-ng"; echo CKEND; exit; }
mkfs -t bfs -q -o 'block_size 2048' $DEV sk > /dev/null 2>&1; mount -t bfs $DEV $M || exit 1
for s in filerace dir rename xattr dentry metamix; do for r in 1 2; do cd $M; $X --$s 2 -t 60 --temp-path $M 2>&1 | grep -a "successful\|fail\|unsucc\|skipped" | tail -2 | cut -c1-140; cd /; sh ~/b64/b94/cf.sh $M "$s $r"; done; done
unmount $M; grep -a "bfs: " /var/log/syslog | grep -v "mounted\|unmount" | cut -d' ' -f2- | sed 's/[0-9]\{3,\}/N/g' | cut -c1-120 | sort | uniq -c | sort -rn | head -6; echo CKEND
