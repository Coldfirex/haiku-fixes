# atgc140.sh: atg 120 s on a fresh BFS on the scratch disk while checkfs -c runs in a loop on the same volume (CheckVisitor reads
# attributes inside a transaction: must not deadlock with a growing attribute); every checkfs has a 300 s limit (rc 124 = hang)
DEV=/dev/disk/usb/0/0/raw; M=/mnt/atgc; cd ~/b141; df /boot | grep -q usb && { echo "BOOT ON USB, REFUSED"; exit 1; }; for m in /*; do [ "$m" = /boot ] && continue; df "$m" 2>/dev/null | grep -q usb/0/0 && unmount "$m"; done; df | grep -q usb/0/0 && { echo "USB STILL MOUNTED, REFUSED"; exit 1; }; mkdir -p $M
mkfs -t bfs -q $DEV atgc > /dev/null 2>&1; mount -t bfs $DEV $M || { echo NOMOUNT; exit 1; }
./atg $M 120 > atgc-run.txt 2>&1 & p=$!; n=0; hang=0; rcs=""
while kill -0 $p 2> /dev/null; do timeout 300 checkfs -c $M > ck-loop.txt 2>&1; rc=$?; n=$((n+1)); rcs="$rcs $rc"; [ $rc = 124 ] && { hang=$((hang+1)); echo "checkfs $n HUNG"; break; }; done
wait $p; echo "atg rc $?: $(cat atgc-run.txt | tail -1)"; echo "checkfs runs during atg: $n, hung $hang, rcs:$(echo $rcs | tr ' ' '\n' | sort | uniq -c | tr '\n' ' ')"
echo "last loop checkfs:"; tr "\r" "\n" < ck-loop.txt | grep -v "nodes processed" | head -8
unmount $M; mount -t bfs $DEV $M && { checkfs -c $M 2>&1 | tr "\r" "\n" | grep -v "nodes processed"; echo "final checkfs rc ${PIPESTATUS[0]}"; unmount $M; }
echo ATGCEND
