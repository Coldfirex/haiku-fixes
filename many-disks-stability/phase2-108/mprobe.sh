#!/bin/sh
# runs on VM 108: mount/unmount loop on all 2 GiB test disks at once (many-disks plan: mount/unmount loop). Only 2 GiB disks are touched.
[ -n "$DISKS" ] || { echo "set DISKS"; exit 1; }
rm -f /tmp/md-stop /tmp/md-done /tmp/mdev0 /tmp/mbad; W=""; T=${T:-300}; i=0; MS=""
for d in $DISKS; do
  D=$d/raw; i=$((i+1)); M=/mnt/md$i
  [ "$(dd if=$D bs=1048576 skip=2047 count=1 2>/dev/null | wc -c)" -eq 1048576 ] || { echo "REFUSED $D: no data at 2047 MiB"; exit 1; }
  df | grep -q "$d" && { echo "REFUSED $D: mounted"; exit 1; }
  mountvolume -lh 2>/dev/null | grep -q "2.0G (${d#/dev/disk/}/raw)" || { echo "REFUSED $D: not a 2.0G disk"; exit 1; }
  mkfs -t bfs -q $D md$i >/dev/null 2>&1 || { echo "mkfs $D FAILED"; exit 1; }
  mkdir -p $M && mount -t bfs $D $M || { echo "mount $D FAILED"; exit 1; }
  df $M | grep -q "Device: $D$" || { echo "NOT MOUNTED $D"; exit 1; }
  MS="$MS $M"; echo "$M $D" >> /tmp/mdev0
done
echo "mounted:$MS"; date
head -c 20000000 /dev/urandom > /tmp/msrc.bin; SUM=$(md5sum < /tmp/msrc.bin | cut -c1-32); N=${N:-40}; busy=0; bad=0; fail=0
c=0; while [ $c -lt $N ]; do c=$((c+1)); P=""
  for M in $MS; do (cp /tmp/msrc.bin $M/f$c && sync && [ "$(md5sum < $M/f$c | cut -c1-32)" = "$SUM" ] || echo "BAD $M c$c" >> /tmp/mbad; rm -f $M/f$((c-1)); ls $M > /dev/null) & P="$P $!"; done
  for p in $P; do wait $p; done
  cp /tmp/mdev0 /tmp/mdev
  while read M D; do n=0; until unmount $M 2>/dev/null; do [ $n = 0 ] && { echo "c$c $M first busy, fdinfo -d $D:"; fdinfo -d $D 2>&1 | head -12; }; n=$((n+1)); [ $n -ge 200 ] && break; sleep 0.05; done
    [ $n -gt 0 ] && { busy=$((busy+1)); echo "c$c $M unmount busy, ok after $n tries x 50 ms"; }
    [ $n -ge 200 ] && { fail=$((fail+1)); echo "c$c $M UNMOUNT FAILED, fdinfo:"; fdinfo -d $D 2>&1 | head -10; continue; }
    mount -t bfs $D $M || { echo "c$c REMOUNT $D FAILED"; fail=$((fail+1)); }
  done < /tmp/mdev
  for M in $MS; do [ -f $M/f$c ] && [ "$(md5sum < $M/f$c | cut -c1-32)" = "$SUM" ] || { bad=$((bad+1)); echo "c$c $M file differs after remount"; }; done
  [ $((c % 10)) = 0 ] && echo "cycle $c $(date +%T) busy $busy failed $fail bad $bad"
done
[ -f /tmp/mbad ] && { echo "write-check failures: $(wc -l < /tmp/mbad)"; head -5 /tmp/mbad; }
echo "cycles $c, unmount retries $busy, unmount/remount failures $fail, files differing after remount $bad"
for M in $MS; do o=$(checkfs -c $M 2>&1); r=$?; echo "checkfs $M (rc $r): $(echo "$o" | tr "\n" " " | tr -s " ")"; unmount $M; echo "final unmount $M rc=$?"; done
echo "syslog unmount lines:"; cat /var/log/syslog.old /var/log/syslog 2>/dev/null | grep -a "fs_unmount\|Partition is busy" | sed "s/^.*fs_unmount/fs_unmount/; s/inode [0-9]*/inode N/" | sort | uniq -c; cat /var/log/syslog.old /var/log/syslog 2>/dev/null | grep -a -m6 "fs_unmount"
grep -a -c "PANIC\|is busy!" /var/log/syslog; echo MDLOAD-DONE
