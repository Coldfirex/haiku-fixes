#!/bin/sh
# runs on VM 108: mixed file systems load: BFS on most 2 GiB test disks, FAT on md2 (AHCI), md5 (virtio-scsi), md7 (virtio-blk); only 2 GiB disks are touched.
[ -n "$DISKS" ] || { echo "set DISKS"; exit 1; }
rm -f /tmp/md-stop /tmp/md-done /tmp/mdfs; W=""; T=${T:-300}; i=0; MS=""
for d in $DISKS; do
  D=$d/raw; i=$((i+1)); M=/mnt/md$i
  [ "$(dd if=$D bs=1048576 skip=2047 count=1 2>/dev/null | wc -c)" -eq 1048576 ] || { echo "REFUSED $D: no data at 2047 MiB"; exit 1; }
  df | grep -q "$d" && { echo "REFUSED $D: mounted"; exit 1; }
  mountvolume -lh 2>/dev/null | grep -q "2.0G (${d#/dev/disk/}/raw)" || { echo "REFUSED $D: not a 2.0G disk"; exit 1; }
  case $i in 2|5|7) FS=fat;; *) FS=bfs;; esac; echo "$M $FS" >> /tmp/mdfs; mkfs -t $FS -q $D md$i >/dev/null 2>&1 || { echo "mkfs $FS $D FAILED"; exit 1; }
  mkdir -p $M && mount -t $FS $D $M || { echo "mount $D FAILED"; exit 1; }
  df $M | grep -q "Device: $D$" || { echo "NOT MOUNTED $D"; exit 1; }
  MS="$MS $M"
done
echo "mounted:$MS"; date
head -c 20000000 /dev/urandom > /tmp/src.bin; SUM=$(md5sum < /tmp/src.bin | cut -c1-32)
for M in $MS; do
  (cd $M && stress-ng --filerace 2 --hdd 1 --hdd-bytes 256M -t ${T}s --temp-path $M > /tmp/$(basename $M).sng 2>&1; echo "rc=$?" >> /tmp/$(basename $M).sng) & W="$W $!"
  (n=0; bad=0; end=$(( $(date +%s) + T )); mkdir -p $M/cp; while [ $(date +%s) -lt $end ] && [ ! -e /tmp/md-stop ]; do cp /tmp/src.bin $M/cp/f$((n % 20)) && [ "$(md5sum < $M/cp/f$((n % 20)) | cut -c1-32)" = "$SUM" ] || bad=$((bad+1)); n=$((n+1)); done; echo "copies $n bad $bad" > /tmp/$(basename $M).cp) & W="$W $!"
done
[ -n "$FULL" ] || (while [ ! -e /tmp/md-done ]; do for M in $MS; do f=$(df $M 2>/dev/null | sed -n "s/.*Free Blocks:.*(\([0-9]*\) blocks).*/\1/p"); [ -n "$f" ] && [ "$f" -lt 76800 ] && { echo "GUARD: $M down to $f blocks at $(date +%T), stopping the load"; touch /tmp/md-stop; kill $(ps | grep "/stress-ng " | grep -v grep | awk "{print \$(NF-3)}") 2>/dev/null; break 2; }; done; sleep 5; done) &
for p in $W; do wait $p; done; touch /tmp/md-done; wait; date
for M in $MS; do echo "== $M: $(grep -a 'successful\|unsuccessful\|failed\|rc=' /tmp/$(basename $M).sng | tr -s ' ' | cut -c1-100 | tr '\n' ' ') | $(cat /tmp/$(basename $M).cp)"; done
for M in $MS; do rm -rf $M/cp; D=$(df $M | sed -n 's/.*Device: //p'); FS=$(awk -v m=$M "\$1==m{print \$2}" /tmp/mdfs); unmount $M || echo "unmount $M FAILED"; mount -t $FS $D $M || echo "remount $M ($FS) FAILED"; [ $FS = fat ] && { echo "fat $M: remounted, $(ls $M | wc -l) entries"; continue; }; echo "checkfs $M: $(checkfs -c $M 2>&1 | tr '\r' '\n' | grep -a 'nodes checked\|not alloc\|already set\|could be f\|(inode =' | tr -s '\t ' ' ' | tr '\n' ' ')"; unmount $M; done
grep -a -c "PANIC\|vnode .* is busy" /var/log/syslog
echo MDLOAD-DONE
