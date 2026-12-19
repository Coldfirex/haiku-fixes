# pw141.sh: fresh BFS on the 4 GiB scratch disk, pwr in all four modes x 2, checkfs -c
DEV=/dev/disk/usb/0/0/raw; M=/mnt/pw; cd ~/b141; df /boot | grep -q usb && { echo "BOOT ON USB, REFUSED"; exit 1; }; for m in /*; do [ "$m" = /boot ] && continue; df "$m" 2>/dev/null | grep -q usb/0/0 && unmount "$m"; done; df | grep -q usb/0/0 && { echo "USB STILL MOUNTED, REFUSED"; exit 1; }; mkdir -p $M
mkfs -t bfs -q $DEV pw > /dev/null 2>&1; mount -t bfs $DEV $M || { echo NOMOUNT; exit 1; }
for r in 1 2; do for m in shared shared-append open-append threads; do t0=$(date +%s); o=$(./pwr $M/t.txt $m 6 20000); echo "round $r $o ($(( $(date +%s) - t0 )) s)"; done; done
rm -f $M/t.txt; unmount $M; mount -t bfs $DEV $M && { checkfs -c $M 2>&1 | tr "\r" "\n" | grep -v "nodes processed"; echo "checkfs rc ${PIPESTATUS[0]}"; unmount $M; }
echo PWEND
