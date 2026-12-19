# sn153.sh (DIAG, allocation trace): fresh BFS + stress-ng --dirmany 2 -t 15s, checkfs -c, up to 16 rounds; on a round with blocks that "could be freed",
# print the DIAG syslog lines (counter, counted, differing blocks) and hexdump the first 96 bytes of each differing block. Stops
# after 2 such rounds. Volume label sn; nothing is repaired.
DEV=/dev/disk/scsi/0/0/0/raw; M=/mnt/sn; cd ~/b153; df | grep -q scsi/0/0/0 && { echo REFUSED; exit 1; }; mkdir -p $M logs; rm -f logs/*
fresh() { unmount $M 2>/dev/null; mkfs -t bfs -q $DEV sn > /dev/null 2>&1 || { echo MKFSFAILED; exit 1; }; mount -t bfs $DEV $M || { echo NOMOUNT; exit 1; }; [ -e $M/t ] && { echo "VOLUME NOT FRESH"; exit 1; }; }
hits=0; for r in $(seq 1 16); do fresh; [ $r = 1 ] && df $M | tr -s ' ' | head -3
 mkdir -p $M/t; timeout 120 stress-ng --dirmany 2 -t 15s --temp-path $M/t > logs/dm$r.txt 2>&1; rc=$?; rm -rf $M/t; sync
 n0=$(wc -l < /var/log/syslog); checkfs -c $M > logs/dm$r.ck 2>&1; c=$?; sleep 1
 fr=$(tr '\r' '\n' < logs/dm$r.ck | grep -o "[0-9]* blocks could be freed" | cut -d' ' -f1); echo "round $r rc $rc checkfs $c freed $fr"
 tail -n +$((n0+1)) /var/log/syslog | grep "DIAG" > logs/dm$r.diag; grep "used_blocks" logs/dm$r.diag | sed 's/^.*DIAG/  DIAG/'
 [ "$fr" = 0 ] && continue; hits=$((hits+1)); grep -v "used_blocks" logs/dm$r.diag | sed 's/^.*DIAG/  DIAG/'; unmount $M
 for b in $(grep -o "differ block [0-9]*" logs/dm$r.diag | awk '{print $3}'); do echo "  block $b:"; dd if=$DEV bs=2048 skip=$b count=1 2>/dev/null | head -c 96 | od -A x -t x1z -v | sed 's/^/    /'; done
 [ $hits -ge 2 ] && break; done
unmount $M 2>/dev/null; echo "rounds with freed blocks: $hits"; echo SN153END
