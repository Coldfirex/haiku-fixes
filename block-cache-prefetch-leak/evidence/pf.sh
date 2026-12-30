#!/bin/bash
# pf.sh MOUNTS LOWROUNDS SWAP_MB: FAT volume mounted again and again; every third prefetch request fails (test kernel). Log: ~/at/pf.log
W=~/at; M=$W/m; I=$W/pf.img; n=${1:-200}; rounds=${2:-3}; sw=${3:-800}; bad=0; exec > $W/pf.log 2>&1
F() { echo "FAIL $*"; bad=$((bad+1)); }
sums() { (cd $M && find . -type f -print0 | sort -z | xargs -0 md5sum 2>&1 | md5sum | cut -c1-32); }
um() { local k; for k in $(seq 1 60); do unmount $M 2>/dev/null && return 0; sleep 1; done; F "$1: unmount"; echo "bad $bad"; echo AT-END; exit 1; }
pft() { cat /var/log/syslog.1 /var/log/syslog.old /var/log/syslog 2>/dev/null | awk '/Welcome to kernel debugger output/{n=0} /PFTEST/{a[n++]=$0} END{print n+0, "lines, last:", (n ? a[n-1] : "none")}' | sed 's/last:.*PFTEST/last: PFTEST/'; }
echo "kernel $(md5sum < /boot/system/kernel_$(uname -m | sed 's/BePC/x86/;s/i.86/x86/') 2>/dev/null | cut -c1-8), free $($W/memhog 100000 1)"; mkdir -p $M; rm -f $I
dd if=/dev/zero of=$I bs=1048576 count=500 2>/dev/null; mkfs -t fat -q $I PFT || F mkfs; mount -t fat $I $M || { F mount; echo AT-END; exit 1; }
for d in $(seq 1 20); do mkdir -p $M/dir$d; for f in $(seq 1 60); do echo "file $f in $d" > "$M/dir$d/a rather long file name number $f.txt"; done; done
for d in 1 2 3 4; do head -c 9000000 /dev/urandom > $M/big$d; done; sync; s=$(sums); c=$(find $M -type f | wc -l); echo "files $c"; [ $c = 1204 ] || F "files $c"
echo "before: $(pft)"
w=0; for r in $(seq 1 $n); do um $r; mount -t fat $I $M || { F "mount $r"; break; }; if [ $((r % 10)) = 0 ]; then [ "$(sums)" = "$s" ] || w=$((w+1)); else find $M > /dev/null; fi; done; [ $w = 0 ] || F "$w sums wrong"
echo "after $r mounts: $(pft)"
for r in $(seq 1 $rounds); do $W/memhog 3 40 $sw > $W/hog.out 2>&1 & v=$!; sleep 5; e=$((SECONDS+32)); k=0; w=0
 while [ $SECONDS -lt $e ]; do um "low $r"; mount -t fat $I $M || { F "low mount $r"; break 2; }; k=$((k+1)); [ "$(sums)" = "$s" ] || w=$((w+1)); done; wait $v; echo "low memory round $r: $k mounts, $w wrong, $(cat $W/hog.out)"; [ $w = 0 ] || F "low $r"; done
um end; sleep 3; echo "at the end: $(pft)"; rm -f $I; rmdir $M; echo "bad $bad"; echo AT-END
