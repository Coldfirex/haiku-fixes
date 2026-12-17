#!/bin/bash
ck() { checkfs -c $1 > /var/shared_memory/ck.txt 2>&1; echo "checkfs $1 exit $?"; tr "\r" "\n" < /var/shared_memory/ck.txt | grep -vE "^ *$|nodes processed|^ *[0-9]+ (nodes|files)? *(checked|processed)" | head -60; }
# pwsoak-remote.sh <seconds per phase>: on VM 108, page writer soak on the 4 GiB scratch disk and /boot together.
T=$1; DEV=/dev/disk/scsi/0/0/0/raw; M=/pwsoak; B=~/pwsoak-boot; L=~/pwsoak.log; exec > $L 2>&1
echo "kernel $(md5sum /boot/system/kernel_x86 | cut -c1-8)"
df | grep -q "$DEV" && { echo "scratch disk is mounted, stopping"; echo SOAK-END; exit 1; }
mkfs -t bfs -q -o "block_size 2048" $DEV pwsoak || { echo "mkfs failed"; echo SOAK-END; exit 1; }
df | grep "/boot$\|scsi"; mkdir -p $M $B; mount -t bfs $DEV $M || { echo "mount failed"; echo SOAK-END; exit 1; }
echo "scratch: $(df $M | grep -i 'total blocks')"
rm -f ~/lanes.txt; head -c 32m /dev/urandom > ~/pw.src; SUM=$(md5sum < ~/pw.src | cut -c1-32); bad=0; copies=0
evidence() { # file, dir: which pages are wrong, and is the source still right
	local n=bad$bad.$(date +%H%M%S).$k E=~/badcopy; mkdir -p $E; mv $1 $2/$n
	echo "  EVIDENCE $n size $(stat -c %s $2/$n) source now $([ "$(md5sum < ~/pw.src | cut -c1-32)" = "$SUM" ] && echo good || echo WRONG) copy again $([ "$(md5sum < $2/$n | cut -c1-32)" = "$SUM" ] && echo good || echo WRONG)"
	cmp -l ~/pw.src $2/$n 2>&1 | awk '/^ *[0-9]+ +[0-7]+ +[0-7]+$/{p=int(($1-1)/4096); c[p]++; if ($3 != 0) nz[p]++; next} {print "  cmp: " $0} END{for (p in c) print p, c[p], nz[p]+0}' | sort -n > $E/$n.pages
	echo "  pages wrong (page, bytes, not zero): $(grep -vc cmp $E/$n.pages)"; head -40 $E/$n.pages; cp $2/$n $E/$n.copy; cp ~/pw.src $E/src; [ "$2" = "$M" ] || mv $2/$n $E/$n.orig; sync; }
lane() { # number, dir, end: one copy loop
	local k=$1 d=$2 e=$3 i=0 c s f; bad=0
	while [ $(date +%s) -lt $e ]; do f=$d/copy$k.$((i%4)); cp ~/pw.src $f; c=$?; s=$(md5sum < $f | cut -c1-32); [ "$s" = "$SUM" ] || { bad=$((bad+1)); echo "BAD COPY in $d lane $k cp exit $c $(date +%H:%M:%S) sum $s"; [ $c = 0 ] && evidence $f $d; }; i=$((i+1)); sync; done; echo "$i $bad" >> ~/lanes.txt; }
integrity() { local e=$(( $(date +%s) + T )) q=; lane 1 $M $e & q="$q $!"; for k in 2 3 4; do lane $k $B $e & q="$q $!"; done; wait $q; copies=$(awk '{n+=$1} END{print n}' ~/lanes.txt); bad=$(awk '{n+=$2} END{print n}' ~/lanes.txt); }
phase() { # name, stress-ng args: the same on both disks
	local n=$1 p=; shift; echo "== $n $(date +%H:%M:%S)"
	for d in $M $B; do mkdir -p $d/s; setarch x86 stress-ng "$@" --timeout ${T}s --verify --temp-path $d/s --metrics-brief > ~/pwsoak-$n-$(basename $d).log 2>&1 & p="$p $!"; done
	integrity; wait $p
	for d in $M $B; do f=~/pwsoak-$n-$(basename $d).log; echo "   $(basename $d): $(grep -E 'passed:|failed:|skipped:' $f | sed 's/.*\] //' | tr '\n' ';' | cut -c1-200)"; grep -iE "fail:|error:" $f | head -3; rm -rf $d/s; done; sync; }
for r in 1 2 3; do phase filerace$r --revio 1 --filerace 2; done
um() { for k in $(seq 1 120); do unmount $M 2>/dev/null && { echo "unmounted after $k tries"; return 0; }; sleep 1; done; echo "STILL BUSY after 2 min"; return 1; }
cp ~/pw.src $M/last; sync; um || { echo SOAK-STALL; exit 1; }; mount -t bfs $DEV $M; echo "after remount: $([ "$(md5sum < $M/last | cut -c1-32)" = $SUM ] && echo same || echo DIFFERENT)"
ck $M; for k in $(seq 1 60); do n=$(grep -c "is busy" /var/log/syslog); sleep 3; [ "$(grep -c "is busy" /var/log/syslog)" = "$n" ] && break; done; ck /boot; um
echo "copies $copies bad $bad; busy lines $(grep -c 'is busy' /var/log/syslog); panics $(grep -ciE 'PANIC' /var/log/syslog)"; rm -rf $B ~/pw.src
echo SOAK-END
