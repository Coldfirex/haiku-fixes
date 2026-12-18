#!/bin/sh
# runs on the laptop: load on the USB disk's existing BFS volume, in its own directory; no mkfs, no checkfs
D=/dev/disk/usb/0/0/raw; M=/mnt/usbmd; T=${T:-600}; W=/mnt/usbmd/claude-usbload
mountvolume -lh | grep -q "pwsoak .*(usb/0/0/raw)" || { echo "REFUSED: usb/0/0 is not the pwsoak volume"; exit 1; }
df | grep -q "usb/0/0" && { echo "REFUSED: already mounted"; exit 1; }
mkdir -p $M && mount -t bfs $D $M || { echo "MOUNT FAILED"; exit 1; }
df $M | grep -q "Device: $D$" || { echo "WRONG MOUNT"; exit 1; }
mkdir -p $W/keep; date; echo "start: $(uname -v)"
head -c 20000000 /dev/urandom > /tmp/usrc.bin; SUM=$(md5sum < /tmp/usrc.bin | cut -c1-32)
for k in 1 2 3 4 5; do cp /tmp/usrc.bin $W/keep/k$k; done; sync
P=""
for g in 1 2 3; do mkdir -p $W/s$g; (cd $W/s$g && stress-ng --filerace 2 --hdd 1 --hdd-bytes 512M -t ${T}s --temp-path $W/s$g > /tmp/us$g.sng 2>&1; echo "rc=$?" >> /tmp/us$g.sng) & P="$P $!"; done
(n=0; bad=0; end=$(( $(date +%s) + T )); mkdir -p $W/cp; while [ $(date +%s) -lt $end ]; do f=$W/cp/f$((n % 30)); cp /tmp/usrc.bin $f && [ "$(md5sum < $f | cut -c1-32)" = "$SUM" ] || bad=$((bad+1)); n=$((n+1)); done; echo "copies $n bad $bad" > /tmp/ucp.txt) & P="$P $!"
for p in $P; do wait $p; done; date
for g in 1 2 3; do echo "== s$g: $(grep -a 'successful\|unsuccessful\|failed\|rc=' /tmp/us$g.sng | tr -s ' ' | cut -c1-100 | tr '\n' ' ')"; done; cat /tmp/ucp.txt
rm -rf $W/s1 $W/s2 $W/s3 $W/cp; sync; unmount $M; echo "unmount rc=$?"
mount -t bfs $D $M || { echo "REMOUNT FAILED"; exit 1; }
for k in 1 2 3 4 5; do [ "$(md5sum < $W/keep/k$k | cut -c1-32)" = "$SUM" ] && echo "keep k$k ok" || echo "keep k$k DIFFERS"; done
rm -rf $W; unmount $M; echo "final unmount rc=$?"; grep -a -c "PANIC\|is busy!\|usb_disk.*error\|timeout" /var/log/syslog
echo USBLOAD-DONE
