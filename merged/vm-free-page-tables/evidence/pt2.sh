# pt2.sh <dev> <name> <iomix-s>: VM soak for vm-free-page-tables. ptrace race test (16 threads, 600 s) first, then as pt1: 1) mmleak variants 1 7 8 (500 rounds); 2) stress-ng iomix 2 for 600 s
# on a fresh BFS on <dev>, "used" every 30 s; 3) mmap-heavy stress-ng stressors 60 s each (correctness), used after each.
# A watchdog kills the loads if free memory falls under 2 GiB. Ends with unmount + checkfs. Refuses the boot disk.
DEV=$1; N=$2; M=/mnt/pt2; O=~/b201/$N; mkdir -p $O; B=$(df /boot | grep "Device:"); case "$B" in *"$(dirname $DEV)"*) echo "REFUSED: boot disk"; exit 1;; esac
md5sum /boot/system/kernel_x86_64 /boot/system/add-ons/kernel/file_systems/bfs | cut -c1-8 | tr '\n' ' '; echo
used() { sysinfo -mem | grep -o "used/max *[0-9]*" | grep -o "[0-9]*$"; }; free() { sysinfo -mem | grep -o "^ *[0-9]* bytes free" | grep -o "[0-9]*"; }
K() { ps | grep -E "stress-ng|mmleak|ptrace" | grep -v grep | awk '{print $(NF-3)}'; }
( while sleep 10; do f=$(free); [ -n "$f" ] && [ "$f" -lt ${WD:-2147483648} ] && { echo "$(date +%T) WATCHDOG: free $f, killing loads" >> $O/watchdog.txt; for r in 1 2 3; do for p in $(K); do kill -9 $p; done; sleep 1; done; }; [ -f $O/done ] && exit 0; done ) & wd=$!
echo "== $(date +%T) ptrace (used $(used))"; ~/b201/ptrace 16 600; echo "ptrace exit $?, used $(used)"
echo "== $(date +%T) mmleak (used $(used))"; cd ~/b201; for v in 1 7 8; do ./mmleak /boot/home/b201/mmf $v 500; done; rm -f /boot/home/b201/mmf; echo "used after mmleak exits: $(used)"
unmount $M 2>/dev/null; for v in $(df 2>/dev/null | awk '/Mounted at:/ {m=$3} /Device:/ {print m" "$2}' | awk -v d="$(dirname $DEV)" 'index($2, d"/")==1 {print $1}'); do echo "unmounting $v (on the scratch disk)"; unmount $v; done
mkfs -t bfs -q $DEV pt > $O/mkfs.txt 2>&1 || { echo "mkfs failed: $(tr "\n" " " < $O/mkfs.txt)"; echo NOMOUNT; touch $O/done; exit 1; }
mkdir -p $M && mount -t bfs $DEV $M 2> $O/mount.txt || { echo "mount failed: $(tr "\n" " " < $O/mount.txt)"; echo NOMOUNT; touch $O/done; exit 1; }
echo "== $(date +%T) iomix ${3:-600} s (used $(used))"; ( cd $M && stress-ng --iomix 2 --iomix-bytes 128M -t ${3:-600} --metrics-brief > $O/iomix.txt 2>&1 ) & lp=$!
u0=$(used); while kill -0 $lp 2>/dev/null; do sleep 30; echo "$(date +%T) used $(used) (+$(( ($(used) - u0) / 1048576 )) MB) free $(free)"; done; wait $lp; echo "iomix exit $?; used after exit $(used)"; grep -E "passed|failed|skipped" $O/iomix.txt | cut -c1-120
for s in "mmap 4" "mmapmany 2" "mremap 2" "madvise 2" "mmapfork 2" "vm 2 --vm-method all" "brk 2" "stack 2" "mmapaddr 2" "mmapfixed 2" "munmap 2" "mprotect 2" "fork 4" "exec 2"; do
 set -- $s; ( cd $M && stress-ng --$1 $2 ${3:+$3 $4} -t 60 --metrics-brief > $O/s-$1.txt 2>&1 ); r=$?; echo "$(date +%T) $1: exit $r, $(grep -oE "(passed|failed|skipped): [0-9]+[^;]*" $O/s-$1.txt | tr '\n' ' ' | cut -c1-90) used $(used)"; done
sync; u=no; for n in 1 2 3 4 5; do unmount $M 2>/dev/null && { u=yes; break; }; sleep 5; done; echo "unmounted: $u"
[ $u = yes ] && { mount -t bfs $DEV $M && checkfs -c $M 2>&1 | grep -v "nodes processed"; echo "checkfs exit $?"; unmount $M; }
touch $O/done; cat $O/watchdog.txt 2>/dev/null; echo "panic/assert lines: $(grep -ac 'PANIC\|ASSERT' /var/log/syslog)"; echo PT2END
