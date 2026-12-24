# so1.sh <raw device> <seconds>: regression soak for vm-write-error-alone on a working disk: trfs (fsync/msync while the same files are
# cut, must give 0 errors) and stress-ng --hdd with fsync at the same time on a fresh BFS; then unmount and checkfs -c.
DEV=$1; T=$2; M=/mnt/so; unmount $M 2> /dev/null
for m in /*; do [ "$m" = /boot ] && continue; df "$m" 2>/dev/null | grep -q "$(dirname $DEV)" && unmount "$m"; done
df | grep -q "$(dirname $DEV)" && { echo "REFUSED: $DEV is still mounted"; exit 1; }
B=$(df /boot | grep "Device:"); case "$B" in *"$(dirname $DEV)"*) echo "REFUSED: boot disk"; exit 1;; esac
md5sum /boot/system/kernel_x86_64 | cut -c1-8; t0=$(date +%s)
mkfs -t bfs -q -o "block_size 2048" $DEV so > /dev/null 2>&1 && mkdir -p $M && mount -t bfs $DEV $M || { echo NOMOUNT; exit 1; }
mkdir -p $M/t $M/s; (cd $M/s && stress-ng --hdd 2 --hdd-opts fsync,wr-rnd --hdd-bytes 128M -t $T --metrics-brief > ~/b170/sng.txt 2>&1; echo "stress-ng exit $?" >> ~/b170/sng.txt) &
~/b170/trfs $M/t $T 4 2>&1; echo "trfs exit $?"; wait; grep -E "hdd|exit|fail|error" ~/b170/sng.txt | cut -c1-150
echo "fsync/msync in syslog: $(grep -c 'Failed to write page' /var/log/syslog) failed-page lines (whole syslog)"
sync; u=no; for n in 1 2 3 4 5; do unmount $M 2>/dev/null && { u=yes; break; }; sleep 3; done; echo "unmounted: $u"
[ $u = yes ] && { echo "checkfs:"; mount -t bfs $DEV $M && checkfs -c $M 2>&1; echo "checkfs exit $?"; unmount $M; }
echo "took $(( $(date +%s) - t0 )) s; panic lines: $(grep -c 'PANIC\|kernel_debugger' /var/log/syslog)"; echo SO1END
