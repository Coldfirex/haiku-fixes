# sn145.sh: which filesystem stressor leaves blocks that "could be freed"? Fresh BFS on the scratch disk; each stressor of the stress-ng
# filesystem class alone for 15 s (2 instances), then checkfs -c on the mounted volume; prints the counters after each. Full logs kept.
DEV=/dev/disk/scsi/0/0/0/raw; M=/mnt/sn; cd ~/b145; df | grep -q scsi/0/0/0 && { echo REFUSED; exit 1; }; mkdir -p $M logs; rm -f logs/*
mkfs -t bfs -q $DEV sn > /dev/null 2>&1; mount -t bfs $DEV $M || { echo NOMOUNT; exit 1; }
L=$(stress-ng --class 'filesystem?' 2>&1 | sed 's/.*stressors://' | tr ' ' '\n' | grep -v '^$'); echo "stressors: $(echo $L | wc -w)"
for s in $L; do mkdir -p $M/t; timeout 120 stress-ng --$s 2 -t 15s --temp-path $M/t > logs/$s.txt 2>&1; rc=$?; rm -rf $M/t; sync
 grep -q "will be skipped\|not implemented" logs/$s.txt && continue
 checkfs -c $M > logs/$s.ck 2>&1; ck=$?; tr '\r' '\n' < logs/$s.ck | grep -o "[0-9]* blocks \(not allocated\|already set\|could be freed\)" | sed 's/ blocks//' | tr '\n' ' ' > logs/$s.n
 nsp=$(grep -ci "no space\|ENOSPC\|errno=28" logs/$s.txt); echo "$s rc $rc nospace-lines $nsp checkfs $ck: $(cat logs/$s.n)"; done
unmount $M; mount -t bfs $DEV $M && { checkfs -c $M 2>&1 | tr "\r" "\n" | grep -v "nodes processed"; echo "final checkfs rc ${PIPESTATUS[0]}"; unmount $M; }
echo SN145END
