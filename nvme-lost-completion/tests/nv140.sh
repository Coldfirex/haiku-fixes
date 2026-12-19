# nv140.sh: fresh BFS on the emulated NVMe disk: 6 parallel copies of a 512 MiB random file, sync, unmount, mount, md5 each; 2 rounds; checkfs -c; nvme syslog lines
DEV=/dev/disk/nvme/0/raw; M=/mnt/nv; cd ~/b140/out; df | grep -q nvme/0 && { echo REFUSED; exit 1; }; mkdir -p $M
[ -f src.bin ] || dd if=/dev/urandom of=src.bin bs=1M count=512 2> /dev/null; want=$(md5sum < src.bin | cut -c1-32)
mkfs -t bfs -q $DEV nv > /dev/null 2>&1; mount -t bfs $DEV $M || { echo NOMOUNT; exit 1; }
l0=$(grep -c "nvme" /var/log/syslog)
for r in 1 2; do t0=$(date +%s); for i in 1 2 3 4 5 6; do cp src.bin $M/f$i & done; wait; sync; t1=$(date +%s)
 unmount $M; mount -t bfs $DEV $M || { echo "NOMOUNT round $r"; exit 1; }; bad=0; for i in 1 2 3 4 5 6; do [ "$(md5sum < $M/f$i | cut -c1-32)" = "$want" ] || bad=$((bad+1)); done
 echo "round $r: 6 x 512 MiB written in $((t1-t0)) s, $bad of 6 differ after remount"; rm -f $M/f*; done
unmount $M; mount -t bfs $DEV $M && { checkfs -c $M 2>&1 | tr "\r" "\n" | grep -v "nodes processed"; echo "checkfs rc ${PIPESTATUS[0]}"; unmount $M; }
echo "nvme syslog lines during the test:"; tail -n +$((l0+1)) /var/log/syslog | grep "nvme" | grep -v "^$" | cut -c1-160 | tail -20
echo "nvme lines since boot with timed out/error/reset: $(grep "nvme" /var/log/syslog | grep -ci "timed out\|error\|reset")"
echo NVEND
