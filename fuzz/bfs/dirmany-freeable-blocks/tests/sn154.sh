# sn154.sh: (1) dirmany alone, 16 rounds, each on a fresh BFS: stress-ng --dirmany 2 -t 15s, then checkfs -c; (2) every filesystem
# stressor alone on one fresh BFS (as sn145.sh), checkfs -c after each. Counters printed; full logs kept in ~/b151/logs.
DEV=/dev/disk/scsi/0/0/0/raw; M=/mnt/sn; cd ~/b154; df | grep -q scsi/0/0/0 && { echo REFUSED; exit 1; }; mkdir -p $M logs; rm -f logs/*
fresh() { unmount $M 2>/dev/null; mkfs -t bfs -q $DEV sn > /dev/null 2>&1 || { echo MKFSFAILED; exit 1; }; mount -t bfs $DEV $M || { echo NOMOUNT; exit 1; }; [ -e $M/t ] && { echo "VOLUME NOT FRESH"; exit 1; }; }
ck() { checkfs -c $M > logs/$1.ck 2>&1; c=$?; tr '\r' '\n' < logs/$1.ck | grep -o "[0-9]* blocks \(not allocated\|already set\|could be freed\)" | sed 's/ blocks//' | tr '\n' ' ' > logs/$1.n; echo "checkfs $c: $(cat logs/$1.n)"; }
for r in $(seq 1 16); do fresh; mkdir -p $M/t; timeout 120 stress-ng --dirmany 2 -t 15s --temp-path $M/t > logs/dm$r.txt 2>&1; rc=$?; rm -rf $M/t; sync
 nsp=$(grep -ci "no space\|ENOSPC\|errno=28" logs/dm$r.txt); echo "dirmany round $r rc $rc nospace-lines $nsp $(ck dm$r)"; done
fresh; L=$(stress-ng --class 'filesystem?' 2>&1 | sed 's/.*stressors://' | tr ' ' '\n' | grep -v '^$'); echo "stressors: $(echo $L | wc -w)"
for s in $L; do mkdir -p $M/t; timeout 120 stress-ng --$s 2 -t 15s --temp-path $M/t > logs/$s.txt 2>&1; rc=$?; rm -rf $M/t; sync
 grep -q "will be skipped\|not implemented" logs/$s.txt && continue
 nsp=$(grep -ci "no space\|ENOSPC\|errno=28" logs/$s.txt); echo "$s rc $rc nospace-lines $nsp $(ck $s)"; done
unmount $M; mount -t bfs $DEV $M && { checkfs -c $M 2>&1 | tr "\r" "\n" | grep -v "nodes processed"; echo "final checkfs rc ${PIPESTATUS[0]}"; unmount $M; }
echo SN154END
