# ls.sh: laptop, real hardware, stress run of the VFS fix boot: stress-ng filesystem class, 15 s per stressor, on a
# fresh BFS on the USB scratch disk (as t150's sn150.sh); then checkfs -c. Runs under nohup, output in ~/pvl/ls.out.
DEV=/dev/disk/usb/0/0/raw; M=/mnt/lvb; cd ~/pvl
df /boot | grep -q usb && { echo "BOOT ON USB, REFUSED"; exit 1; }
for m in /*; do [ "$m" = /boot ] && continue; df "$m" 2>/dev/null | grep -q usb/0/0 && unmount "$m"; done
df | grep -q usb/0/0 && { echo "USB STILL MOUNTED, REFUSED"; exit 1; }
mkdir -p $M; mkfs -t bfs -q $DEV lvb > /dev/null 2>&1; mount -t bfs $DEV $M || { echo NOMOUNT; exit 1; }
mkdir -p $M/t; echo "soak start $(date +%T)"
stress-ng --class filesystem --seq 0 -t 15s --temp-path $M/t --metrics-brief 2>&1 | grep --line-buffered -iE "passed|failed|skipped|untrustworthy|fail:|error|stressor" | cut -c1-200
echo "stress-ng rc ${PIPESTATUS[0]} end $(date +%T)"; rm -rf $M/t; unmount $M
mount -t bfs $DEV $M && { checkfs -c $M 2>&1 | tr "\r" "\n" | grep -v "nodes processed"; echo "checkfs rc ${PIPESTATUS[0]}"; unmount $M; }
echo LSEND
