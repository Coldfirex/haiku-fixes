# tt292b: tt292 plus fdinfo when the unmount after the repair fails.
# tt292.sh <label> [kernel] : checkfs under load. A fresh BFS on the 4 GiB scratch disk; stress-ng (hdd, revio, filerace,
# dentry: create/delete churn, so vnodes are freed while checkfs walks) for 8 min; checkfs -c every 20 s meanwhile (FULL
# output kept, exit counted); then the load stops, one repairing checkfs, remount, checkfs -c. syslog/PANIC counted.
L=$1; K=${2:-kernel_x86_64}; B=$(dirname $0); O=$B/res292-$L; rm -rf $O; mkdir -p $O; exec > $O/out.txt 2>&1; M=/mnt/ld292; mkdir -p $M
echo "kernel $(md5sum < /boot/system/$K | cut -c1-8) bfs $(md5sum < /boot/system/add-ons/kernel/file_systems/bfs | cut -c1-8)"
SD=; for d in $(find /dev/disk -name raw); do df | grep -q " $d" && continue; s=$(dd if=$d bs=1M skip=4095 count=1 2>/dev/null | wc -c | tr -d ' '); t=$(dd if=$d bs=1M skip=4096 count=1 2>/dev/null | wc -c | tr -d ' '); [ "$s" = 1048576 ] && [ "$t" = 0 ] && { SD=$d; break; }; done
echo "scratch $SD"; [ -n "$SD" ] || { echo "NO SCRATCH"; echo TT292END; exit 1; }
s0=$(wc -l < /var/log/syslog); mkfs -t bfs -q $SD ld > /dev/null 2>&1; mount -t bfs $SD $M || { echo NOMOUNT; echo TT292END; exit 1; }
mkdir -p $M/s; (cd $M/s; stress-ng --hdd 2 --revio 2 --filerace 2 --dentry 2 -t 480s --temp-path $M/s > $O/sng.txt 2>&1) & sp=$!
n=0; e0=0; e1=0; eo=0; sleep 20
while kill -0 $sp 2>/dev/null; do n=$((n+1)); checkfs -c $M > $O/ck$n.txt 2>&1; rc=$?; case $rc in 0) e0=$((e0+1));; 1) e1=$((e1+1));; *) eo=$((eo+1));; esac
 echo "  check $n exit $rc: $(tr '\r' '\n' < $O/ck$n.txt | grep -a 'Repairing failed\|could not be opened\|nodes checked\|not allocated\|already set\|could be freed' | tr -d '\t' | sort | uniq -c | tr -s ' ' | tr '\n' ' ')"; sleep 20; done
wait $sp; echo "stress-ng: $(grep -ai 'passed\|failed:\|untrustworthy' $O/sng.txt | tail -3 | tr '\n' ' ')"
echo "checks under load: $n, exit 0: $e0, exit 1: $e1, other: $eo"
rm -rf $M/s/* 2>/dev/null; sync; checkfs $M > $O/rep.txt 2>&1; rc=$?; echo "repair after the load, exit $rc, FULL output:"; tr '\r' '\n' < $O/rep.txt | grep -av "^ *$\|nodes processed" | sed 's/^/    /'
unmount $M 2>/dev/null || { echo "BUSY after repair, fdinfo -D: $(fdinfo -D $SD 2>&1 | tr "\n" " " | cut -c1-300)"; echo "  fdinfo -d: $(fdinfo -d $SD 2>&1 | head -12 | tr "\n" "|" | cut -c1-500)"; echo "  teams: $(ps | wc -l), stress: $(ps | grep -c "[s]tress-ng")"; sleep 30; unmount $M 2>/dev/null && echo "  unmount after 30 s: ok" || echo "  STILL MOUNTED"; }; mount | grep -q " $M" || mount -t bfs $SD $M; checkfs -c $M > $O/fin.txt 2>&1; rc=$?; echo "after remount checkfs -c exit $rc, FULL output:"; tr '\r' '\n' < $O/fin.txt | grep -av "^ *$\|nodes processed" | sed 's/^/    /'; unmount $M
echo "syslog bfs lines: $(tail -n +$s0 /var/log/syslog | grep -ac 'bfs:'), 'not all inodes': $(tail -n +$s0 /var/log/syslog | grep -ac 'not all inodes'), PANIC lines: $(grep -ac 'PANIC\|ASSERT' /var/log/syslog)"; echo TT292END
