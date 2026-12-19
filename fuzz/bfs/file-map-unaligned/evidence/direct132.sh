# direct132.sh: shrinkstress straight on the USB disk (no image file), 10 cycles per block size, same as imgtest's shrink part
DEV=/dev/disk/usb/0/0/raw; M=/mnt/dirO; cd ~/b133; df | grep -q usb/0/0 && { echo REFUSED; exit 1; }; mkdir -p $M; bad=0
for BS in 4096 1024 2048; do mkfs -t bfs -q -o "block_size $BS" $DEV dirO > /dev/null 2>&1; mount -t bfs $DEV $M || { echo NOMOUNT; exit 1; }
 for c in $(seq 1 10); do mkdir $M/d; ./shrinkstress run $M/d 6 $((BS+c)) 4000 > /dev/null 2>&1; unmount $M; mount -t bfs $DEV $M || exit 1
  v=$(./shrinkstress verify $M/d 6 2>&1 | tr '\n' ' '); echo "$v" | grep -q " 0 bad" || bad=$((bad+1)); echo "$(date +%T) direct bs $BS cycle $c: $v"; rm -rf $M/d; done
 unmount $M; done; echo "DIRECTEND bad $bad"
