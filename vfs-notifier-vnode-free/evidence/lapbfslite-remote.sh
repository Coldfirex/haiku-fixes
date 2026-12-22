#!/bin/bash
ck() { checkfs -c $1 > /var/shared_memory/ck.txt 2>&1; echo "checkfs $1 exit $?"; tr "\r" "\n" < /var/shared_memory/ck.txt | grep -vE "^ *$|nodes processed|^ *[0-9]+ (nodes|files)? *(checked|processed)" | head -60; }
# lapbfslite-remote.sh <seconds per phase> <partition>: laptop copy of bfslite-remote.sh (scratch = a USB disk partition). the fatlite load with the scratch disk as BFS (the FAT scratch hits the known FAT double free, hf fat-cluster-double-free).
T=$1; DEV=$2; M=/pwsoak; B=~/pwsoak-boot; L=~/pwsoak.log; exec > $L 2>&1
echo "kernel $(md5sum /boot/system/kernel_x86_64 | cut -c1-8)"
df | grep -q "$DEV" && { echo "scratch disk is mounted, stopping"; echo SOAK-END; exit 1; }
mkfs -t bfs -q $DEV PWSOAK > /dev/null 2>&1 || { echo "mkfs failed"; echo SOAK-END; exit 1; }
df | grep "/boot$\|scsi"; mkdir -p $M $B; mount -t bfs $DEV $M || { echo "mount failed"; echo SOAK-END; exit 1; }
echo "scratch: $(df $M | grep -i 'total blocks')"
head -c 32m /dev/urandom > ~/pw.src; SUM=$(md5sum < ~/pw.src | cut -c1-32); bad=0; copies=0
integrity() { # copy, sync, compare while the stressors run
	local e=$(( $(date +%s) + T )) i=0
	while [ $(date +%s) -lt $e ]; do for d in $M $B; do cp ~/pw.src $d/copy$((i%4)); s=$(md5sum < $d/copy$((i%4)) | cut -c1-32); copies=$((copies+1)); [ "$s" = "$SUM" ] || { bad=$((bad+1)); echo "BAD COPY in $d"; }; done; i=$((i+1)); sync; done; }
phase() { # name, stress-ng args: the same on both disks
	local n=$1 p=; shift; echo "== $n $(date +%H:%M:%S)"
	for d in $M $B; do mkdir -p $d/s; stress-ng "$@" --timeout ${T}s --verify --temp-path $d/s --metrics-brief > ~/pwsoak-$n-$(basename $d).log 2>&1 & p="$p $!"; done
	integrity; wait $p
	for d in $M $B; do f=~/pwsoak-$n-$(basename $d).log; echo "   $(basename $d): $(grep -E 'passed:|failed:|skipped:' $f | sed 's/.*\] //' | tr '\n' ';' | cut -c1-200)"; grep -iE "fail:|error:" $f | head -3; rm -rf $d/s; done; sync; }
phase filerace --filerace 2 --unlink 1
phase hdd --hdd 2 --hdd-bytes 256m
phase meta --dentry 1 --rename 1 --unlink 1 --dir 1 --link 1
phase mmapmix --mmap 2 --mmap-bytes 256m --mmap-file --hdd 1 --hdd-bytes 128m
um() { for k in $(seq 1 120); do unmount $M 2>/dev/null && { echo "unmounted after $k tries"; return 0; }; sleep 1; done; echo "STILL BUSY after 2 min"; return 1; }
cp ~/pw.src $M/last; sync; um || { echo SOAK-STALL; exit 1; }; mount -t bfs $DEV $M; echo "after remount: $([ "$(md5sum < $M/last | cut -c1-32)" = $SUM ] && echo same || echo DIFFERENT)"
ck $M; for k in $(seq 1 60); do n=$(grep -c "is busy" /var/log/syslog); sleep 3; [ "$(grep -c "is busy" /var/log/syslog)" = "$n" ] && break; done; :; um
ck /boot; echo "copies $copies bad $bad; busy lines $(grep -c 'is busy' /var/log/syslog); panics $(grep -ciE 'PANIC' /var/log/syslog)"; rm -rf $B ~/pw.src
echo SOAK-END
