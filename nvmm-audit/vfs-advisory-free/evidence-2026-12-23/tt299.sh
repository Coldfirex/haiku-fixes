# tt299.sh <label> <check 0|1> <secs>: fresh BFS on the 4 GiB scratch, stress-ng hdd/revio/filerace/dentry x2; with
# check=1 also checkfs -c every 20 s; then (check=1) one repair; then unmount; if busy: fdinfo, wait, retry.
L=$1; CK=$2; T=$3; B=$(dirname $0); O=$B/res299-$L; rm -rf $O; mkdir -p $O; exec > $O/out.txt 2>&1; M=/mnt/st299
SD=; for d in $(find /dev/disk -name raw); do df | grep -q " $d" && continue; s=$(dd if=$d bs=1M skip=4095 count=1 2>/dev/null | wc -c | tr -d ' '); t=$(dd if=$d bs=1M skip=4096 count=1 2>/dev/null | wc -c | tr -d ' '); [ "$s" = 1048576 ] && [ "$t" = 0 ] && { SD=$d; break; }; done
[ -n "$SD" ] || { echo "NO SCRATCH"; echo TT299END; exit 1; }
echo "kernel $(md5sum < /boot/system/kernel_x86_64 | cut -c1-8) bfs $(md5sum < /boot/system/add-ons/kernel/file_systems/bfs | cut -c1-8) check $CK secs $T"
mkdir -p $M; mkfs -t bfs -q $SD st > /dev/null 2>&1; mount -t bfs $SD $M || { echo NOMOUNT; echo TT299END; exit 1; }
mkdir -p $M/s; (cd $M/s; stress-ng --hdd 2 --revio 2 --filerace 2 --dentry 2 -t ${T}s --temp-path $M/s > $O/sng.txt 2>&1) & sp=$!
n=0; e=0; sleep 20; while kill -0 $sp 2>/dev/null; do if [ $CK = 1 ]; then n=$((n+1)); checkfs -c $M > /dev/null 2>&1 || e=$((e+1)); fi; sleep 20; done
wait $sp; echo "stress-ng: $(grep -ai 'passed\|failed:' $O/sng.txt | tr '\n' ' ' | cut -c1-200)"; grep -ai 'fail\|error' $O/sng.txt | grep -v 'failed: 0' | head -5
echo "checks $n, nonzero $e"; rm -rf $M/s; sync
unmount $M 2>/dev/null && echo "unmount after load: ok" || { echo "unmount after load: BUSY, fdinfo: $(fdinfo -D $SD 2>&1 | tr '\n' ' ' | cut -c1-300)"; }
if [ $CK = 1 ] && mount | grep -q " $M"; then checkfs $M > /dev/null 2>&1; echo "repair exit $?"; unmount $M 2>/dev/null && echo "unmount after repair: ok" || echo "unmount after repair: BUSY"; fi
if [ $CK = 1 ] && ! mount | grep -q " $M"; then mount -t bfs $SD $M; checkfs $M > /dev/null 2>&1; echo "repair (remounted) exit $?"; unmount $M 2>/dev/null && echo "unmount after repair: ok" || echo "unmount after repair: BUSY"; fi
mount | grep -q " $M" && { sleep 30; unmount $M 2>/dev/null && echo "unmount after 30 s: ok" || echo "STILL MOUNTED, fdinfo -d: $(fdinfo -d $SD 2>&1 | head -10 | tr '\n' '|' | cut -c1-400)"; }
echo TT299END
