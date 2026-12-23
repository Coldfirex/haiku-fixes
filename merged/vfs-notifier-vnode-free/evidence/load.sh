#!/bin/bash
# pwsoak-remote.sh <seconds per phase>: on VM 108, page writer soak on the 4 GiB scratch disk and /boot together.
T=$1; DEV=/dev/disk/scsi/0/0/0/raw; M=/pwsoak; B=~/pwsoak-boot; L=~/pwsoak.log; exec > $L 2>&1
echo "kernel $(md5sum /boot/system/kernel_x86 | cut -c1-8)"
df | grep -q "$DEV" && { echo "scratch disk is mounted, stopping"; echo SOAK-END; exit 1; }
mkfs -t bfs -q -o "block_size 2048" $DEV pwsoak || { echo "mkfs failed"; echo SOAK-END; exit 1; }
df | grep "/boot$\|scsi"; mkdir -p $M $B; mount -t bfs $DEV $M || { echo "mount failed"; echo SOAK-END; exit 1; }
echo "scratch: $(df $M | grep -i 'total blocks')"
head -c 32m /dev/urandom > ~/pw.src; SUM=$(md5sum < ~/pw.src | cut -c1-32); bad=0; copies=0
integrity() { # copy, sync, compare while the stressors run
	local e=$(( $(date +%s) + T )) i=0
	while [ $(date +%s) -lt $e ]; do for d in $M $B; do cp ~/pw.src $d/copy$((i%4)); s=$(md5sum < $d/copy$((i%4)) | cut -c1-32); copies=$((copies+1)); [ "$s" = "$SUM" ] || { bad=$((bad+1)); echo "BAD COPY in $d"; }; done; i=$((i+1)); sync; done; }
phase() { # name, stress-ng args: the same on both disks
	local n=$1 p=; shift; echo "== $n $(date +%H:%M:%S)"
	for d in $M $B; do mkdir -p $d/s; setarch x86 stress-ng "$@" --timeout ${T}s --verify --temp-path $d/s --metrics-brief > ~/pwsoak-$n-$(basename $d).log 2>&1 & p="$p $!"; done
	integrity; wait $p
	for d in $M $B; do f=~/pwsoak-$n-$(basename $d).log; echo "   $(basename $d): $(grep -E 'passed:|failed:|skipped:' $f | sed 's/.*\] //' | tr '\n' ';' | cut -c1-200)"; grep -iE "fail:|error:" $f | head -3; rm -rf $d/s; done; sync; }
for r in 1 2 3; do phase filerace$r --revio 1 --filerace 2; done
um() { for k in $(seq 1 120); do unmount $M 2>/dev/null && { echo "unmounted after $k tries"; return 0; }; sleep 1; done; echo "STILL BUSY after 2 min"; return 1; }
cp ~/pw.src $M/last; sync; um || { echo SOAK-STALL; exit 1; }; mount -t bfs $DEV $M; echo "after remount: $([ "$(md5sum < $M/last | cut -c1-32)" = $SUM ] && echo same || echo DIFFERENT)"
checkfs -c $M 2>&1 | tail -6; for k in $(seq 1 60); do n=$(grep -c "is busy" /var/log/syslog); sleep 3; [ "$(grep -c "is busy" /var/log/syslog)" = "$n" ] && break; done; checkfs -c /boot 2>&1 | tail -6; um
echo "copies $copies bad $bad; busy lines $(grep -c 'is busy' /var/log/syslog); panics $(grep -ciE 'PANIC' /var/log/syslog)"; rm -rf $B ~/pw.src
echo SOAK-END
