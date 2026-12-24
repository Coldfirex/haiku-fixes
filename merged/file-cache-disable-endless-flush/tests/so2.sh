# so2.sh <raw device> <seconds>: trfs (fsync/msync racing truncates) on a fresh BFS; then the failed-page lines it caused, by message.
# With the fix, a page cut away while it was written says "Partial write" (no error reported); without it "General system error".
DEV=$1; T=$2; M=/mnt/so; unmount $M 2> /dev/null
for m in /*; do [ "$m" = /boot ] && continue; df "$m" 2>/dev/null | grep -q "$(dirname $DEV)" && unmount "$m"; done
df | grep -q "$(dirname $DEV)" && { echo "REFUSED: $DEV is still mounted"; exit 1; }
B=$(df /boot | grep "Device:"); case "$B" in *"$(dirname $DEV)"*) echo "REFUSED: boot disk"; exit 1;; esac
mkfs -t bfs -q -o "block_size 2048" $DEV so > /dev/null 2>&1 && mkdir -p $M && mount -t bfs $DEV $M || { echo NOMOUNT; exit 1; }
mkdir -p $M/t; s0=$(cat /var/log/syslog* | grep -c "Failed to write page"); ~/b173/trfs $M/t $T 4 2>&1 | grep -v "^write failed: No error"; echo "trfs exit $?"
sleep 5; echo "failed-page lines by message (all syslogs, $(( $(cat /var/log/syslog* | grep -c 'Failed to write page') - s0 )) new; rotation may hide some):"
cat /var/log/syslog* | grep "Failed to write page" | sed -E 's/.*page 0x[0-9a-f]+: //' | sort | uniq -c
sync; unmount $M; echo "checkfs:"; mount -t bfs $DEV $M && checkfs -c $M 2>&1 | grep -v "nodes processed"; echo "checkfs exit $?"; unmount $M; echo SO2END
