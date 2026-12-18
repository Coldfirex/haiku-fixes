#!/bin/sh
# runs on VM 109: BFS load on all test disks at once. Only 3 GiB disks are touched.
DISKS="/dev/disk/scsi/0/0/0 /dev/disk/scsi/1/1/0 /dev/disk/scsi/1/2/0 /dev/disk/scsi/1/3/0 /dev/disk/scsi/1/4/0 /dev/disk/scsi/1/5/0"
T=${T:-300}; i=0; MS=""
for d in $DISKS; do
  D=$d/raw; i=$((i+1)); M=/mnt/md$i
  [ "$(dd if=$D bs=1048576 skip=3071 count=1 2>/dev/null | wc -c)" -eq 1048576 ] || { echo "REFUSED $D: no data at 3071 MiB"; exit 1; }
  df | grep -q "$d" && { echo "REFUSED $D: mounted"; exit 1; }
  mkfs -t bfs -q $D md$i >/dev/null 2>&1 || { echo "mkfs $D FAILED"; exit 1; }
  mkdir -p $M && mount -t bfs $D $M || { echo "mount $D FAILED"; exit 1; }
  df $M | grep -q "Device: $D$" || { echo "NOT MOUNTED $D"; exit 1; }
  MS="$MS $M"
done
echo "mounted:$MS"; date
head -c 20000000 /dev/urandom > /tmp/src.bin; SUM=$(md5sum < /tmp/src.bin | cut -c1-32)
for M in $MS; do
  (cd $M && stress-ng --filerace 2 --hdd 1 --hdd-bytes 256M -t ${T}s --temp-path $M > /tmp/$(basename $M).sng 2>&1; echo "rc=$?" >> /tmp/$(basename $M).sng) &
  (n=0; bad=0; end=$(( $(date +%s) + T )); mkdir -p $M/cp; while [ $(date +%s) -lt $end ]; do cp /tmp/src.bin $M/cp/f$((n % 20)) && [ "$(md5sum < $M/cp/f$((n % 20)) | cut -c1-32)" = "$SUM" ] || bad=$((bad+1)); n=$((n+1)); done; echo "copies $n bad $bad" > /tmp/$(basename $M).cp) &
done
wait; date
for M in $MS; do echo "== $M: $(grep -a 'successful\|unsuccessful\|failed\|rc=' /tmp/$(basename $M).sng | tr -s ' ' | cut -c1-100 | tr '\n' ' ') | $(cat /tmp/$(basename $M).cp)"; done
echo "== after wait: leftover load processes"; ps -a | grep -aE "stress-ng|cp |md5sum" | grep -v grep
for M in $MS; do echo "$M dev $(stat -c %d $M)"; done
for M in $MS; do rm -rf $M/cp; done; sync; sleep 10
echo "== unmount try 1 (10 s after the load)"; for M in $MS; do unmount $M && echo "unmounted $M" || echo "BUSY $M"; done
sleep 60; echo "== unmount try 2 (70 s after)"; for M in $(df | awk '$1 ~ /^\/mnt\/md/ {print $1}'); do unmount $M && echo "unmounted $M" || echo "BUSY $M"; done
L=$(ps -a | grep -a "stress-ng" | grep -v grep | awk '{print $(NF-3)}'); echo "leftover stress-ng pids: $L"
if [ -n "$L" ]; then kill $L; sleep 5; kill -9 $L 2>/dev/null; sleep 5; echo "== unmount try 3 (after killing leftovers)"; for M in $(df | awk '$1 ~ /^\/mnt\/md/ {print $1}'); do unmount $M && echo "unmounted $M" || echo "BUSY $M"; done; fi
echo "still mounted: $(df | awk '$1 ~ /^\/mnt\/md/ {print $1}' | tr '\n' ' ')"
echo "busy lines in syslog: $(grep -a -c 'is busy' /var/log/syslog)"; n=$(grep -a -c 'is busy' /var/log/syslog); sleep 10; echo "busy lines in 10 s, now idle: $(( $(grep -a -c 'is busy' /var/log/syslog) - n ))"
grep -a "is busy" /var/log/syslog | tail -3
echo MDLOAD-DONE
