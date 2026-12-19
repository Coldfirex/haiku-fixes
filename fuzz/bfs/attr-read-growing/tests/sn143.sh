# sn143.sh: stress-ng filesystem class, 15 s per stressor, on a fresh BFS on the USB scratch disk (laptop); then checkfs -c
DEV=/dev/disk/usb/0/0/raw; M=/mnt/sn; cd ~/b143; df /boot | grep -q usb && { echo "BOOT ON USB, REFUSED"; exit 1; }; for m in /*; do [ "$m" = /boot ] && continue; df "$m" 2>/dev/null | grep -q usb/0/0 && unmount "$m"; done; df | grep -q usb/0/0 && { echo "USB STILL MOUNTED, REFUSED"; exit 1; }; mkdir -p $M
mkfs -t bfs -q $DEV sn > /dev/null 2>&1; mount -t bfs $DEV $M || { echo NOMOUNT; exit 1; }
mkdir -p $M/t; stress-ng --class filesystem --seq 0 -t 15s --temp-path $M/t --metrics-brief --timeout 15s 2>&1 | grep -i "passed\|failed\|skipped\|untrustworthy\|error\|stressor" | grep -v "^$" | cut -c1-200 | tail -30
echo "stress-ng rc ${PIPESTATUS[0]}"; rm -rf $M/t; unmount $M; mount -t bfs $DEV $M && { checkfs -c $M 2>&1 | tr "\r" "\n" | grep -v "nodes processed"; echo "checkfs rc ${PIPESTATUS[0]}"; unmount $M; }
echo SNEND
