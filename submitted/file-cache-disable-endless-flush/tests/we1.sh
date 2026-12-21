# we1.sh <raw device> <full|fsync> [extents, default 8192, >1036 needed]: a file of that many separate runs on a fresh BFS (2048-byte blocks): its write-back fails
# with "Bad data" (#1493, double indirect range, still open). frag rewrites it through the cache and calls fsync();
# "full" then opens it with O_NOCACHE (as mounting a disk image does) and waits up to 120 s. Then the file is removed
# (its unwritable pages go with it) and the volume unmounted. Needs ~/b170/frag and ~/b170/ncopen.
DEV=$1; MODE=$2; N=${3:-8192}; M=/mnt/we; unmount $M 2> /dev/null
for m in /*; do [ "$m" = /boot ] && continue; df "$m" 2>/dev/null | grep -q "$(dirname $DEV)" && unmount "$m"; done
df | grep -q "$(dirname $DEV)" && { echo "REFUSED: $DEV is still mounted"; exit 1; }
B=$(df /boot | grep "Device:"); case "$B" in *"$(dirname $DEV)"*) echo "REFUSED: boot disk"; exit 1;; esac
t0=$(grep -c "" /var/log/syslog)
mkfs -t bfs -q -o "block_size 2048" $DEV we > /dev/null 2>&1 && mkdir -p $M && mount -t bfs $DEV $M || { echo NOMOUNT; exit 1; }
mkdir -p $M/f; echo "$(date +%T) frag: $(~/b170/frag $M/f $N 2>&1 | tail -1)"; sleep 10
echo "syslog since start:"; tail -n +$((t0+1)) /var/log/syslog | grep -aE "Bad data|PageWriteWrapper|could not write|failed to write" | sed -E 's/0x[0-9a-f]+/P/g' | cut -c1-90 | sort | uniq -c | sort -rn | head -4
if [ $MODE = full ]; then
	(nohup ~/b170/ncopen $M/f/target > ~/b170/nco.txt 2>&1 &); for i in $(seq 1 24); do sleep 5; [ -s ~/b170/nco.txt ] && break; done
	echo "$(date +%T) ncopen: $(cat ~/b170/nco.txt 2>/dev/null)"; echo "ncopen still running: $(ps | grep -c '[n]copen')"
	ps | grep -q "[n]copen" && { echo "LOOP: ncopen did not return, no cleanup (needs a reset)"; uptime; echo "panic lines: $(tail -n +$((t0+1)) /var/log/syslog | grep -c 'PANIC\|kernel_debugger')"; echo WE1END; exit 0; }
fi
rm -f $M/f/target; sync; u=no; for n in 1 2 3 4 5; do unmount $M 2>/dev/null && { u=yes; break; }; sleep 3; done; echo "unmounted: $u"
[ $u = yes ] && { echo "checkfs:"; mount -t bfs $DEV $M && checkfs -c $M 2>&1; echo "checkfs exit $?"; unmount $M; }
echo "panic lines: $(tail -n +$((t0+1)) /var/log/syslog | grep -c 'PANIC\|kernel_debugger')"; echo WE1END
