# lv.sh <tag> [soak]: laptop, real hardware. Fresh BFS on the USB scratch disk, a 2 GiB image file on it registered
# with diskimage and formatted FAT32; negtrunc on FAT, the USB BFS and /boot; stress-ng --hdd on FAT; with "soak" also the
# filesystem class (15 s each) on FAT. Then checkfs -c of the USB BFS.
DEV=/dev/disk/usb/0/0/raw; M=/mnt/lvb; F=/mnt/lvf; T=$1; cd ~/pvl
df /boot | grep -q usb && { echo "BOOT ON USB, REFUSED"; exit 1; }
for m in /*; do [ "$m" = /boot ] && continue; df "$m" 2>/dev/null | grep -q usb/0/0 && unmount "$m"; done
df | grep -q usb/0/0 && { echo "USB STILL MOUNTED, REFUSED"; exit 1; }
mkdir -p $M $F; mkfs -t bfs -q $DEV lvb > /dev/null 2>&1; mount -t bfs $DEV $M || { echo NOMOUNT; exit 1; }
dd if=/dev/zero of=$M/fat.img bs=1M count=0 seek=2048 2>/dev/null; IMG=$(diskimage register $M/fat.img | grep -o "/dev/disk/virtual/files/[0-9]*/raw")
[ -n "$IMG" ] || { echo "NO IMAGE DEVICE"; unmount $M; exit 1; }; echo "image $IMG"
mkfs -t fat -q $IMG lvf > /dev/null 2>&1; mount -t fat $IMG $F || { echo "NO FAT MOUNT"; diskimage unregister $IMG; unmount $M; exit 1; }
df $F | tail -1 | cut -c1-60
echo "== $T negtrunc FAT"; ./negtrunc $F/n.f; echo "== $T negtrunc USB BFS"; ./negtrunc $M/n.f; echo "== $T negtrunc /boot BFS"; ./negtrunc ~/pvl/n.f
mkdir -p $F/t; echo "== $T stress-ng hdd on FAT"; stress-ng --hdd 2 --hdd-bytes 256m -t 60s --temp-path $F/t --metrics-brief 2>&1 | grep -E "passed|failed|fail:|error" | cut -c1-160 | head
if [ "$2" = soak ]; then echo "== $T stress-ng filesystem class on FAT"; stress-ng --class filesystem --seq 0 -t 15s --temp-path $F/t --metrics-brief 2>&1 | grep -iE "passed|failed|skipped|untrustworthy" | cut -c1-200 | tail -6; fi
rm -rf $F/t; unmount $F; diskimage unregister $IMG; rm -f $M/fat.img; unmount $M
mount -t bfs $DEV $M && { checkfs -c $M 2>&1 | tr "\r" "\n" | grep -v "nodes processed"; echo "checkfs rc ${PIPESTATUS[0]}"; unmount $M; }
echo LVEND $T
