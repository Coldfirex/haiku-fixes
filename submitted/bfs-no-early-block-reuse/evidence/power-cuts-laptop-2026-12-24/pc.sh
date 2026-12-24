#!/bin/sh
# pc.sh <label> pcprep|pcstart|pccheck <n> [last]|boot|final: laptop power cuts for #1718, adapted from
# nvmm-audit tt273.sh (same load: 4 writers append 0x5a and cut files to a third). Disk = the Seagate USB
# test disk (identity checked); pcprep fills only 4 GiB with 0x02 (2 TB disk). boot = read-only checkfs
# of the NVMe boot volume, full output. final = fresh "fstest" volume again.
L=$1; P=${2:-test}; B=$(dirname $0); O=$B/res-$L; mkdir -p $O
SD=/dev/disk/usb/0/0/raw
{ ~/t15585/driveinfo $SD 2>&1; ~/t15585/devinfo $SD 2>&1; } | grep -q "Seagate BUP Slim BK" || { echo "NOT THE TEST DISK" | tee -a $O/pc.txt; exit 1; }
case $P in
boot) echo "== boot volume $(date +%T) $3"; checkfs -c /boot > /tmp/pcboot.txt 2>&1; rc=$?; tr "\r" "\n" < /tmp/pcboot.txt | grep -av "^ *$\|nodes processed"; echo "checkfs /boot exit $rc";;
final) for m in $(df | grep -F " $SD" | cut -d" " -f1); do unmount $m; done; mkfs -t bfs -q -o "block_size 2048" $SD fstest > /dev/null 2>&1 && echo "fstest volume recreated";;
pcprep) M=/mnt/pc273; mkdir -p $M; ck() { checkfs -c $M 2>&1 | tr "\r" "\n" | grep -av "^ *$\|nodes processed" | sed "s/^/     /"; echo "     checkfs exit ${PIPESTATUS[0]}"; }; exec >> $O/pc.txt 2>&1
 for m in $(df | grep -F " $SD" | cut -d' ' -f1); do unmount $m; done
 mkfs -t bfs -q $SD pc273 > /dev/null 2>&1 && mount -t bfs $SD $M || { echo "PCPREP FAILED"; exit 1; }
 head -c 1048576 /dev/zero | tr '\000' '\002' > /tmp/two; n=0; while [ $n -lt 4096 ] && cat /tmp/two >> $M/fill 2>/dev/null; do n=$((n+1)); done; rm -f $M/fill; sync
 echo "pcprep $L: filled $n MiB with 0x02 and freed"; unmount $M; mount -t bfs $SD $M; echo PCPREPEND;;
pcstart) M=/mnt/pc273; mkdir -p $M; for w in 1 2 3 4; do (r=$w; while :; do f=$M/w$w; s=$(( (r % 16 + 1) * 65536 )); head -c $s /dev/zero | tr '\000' '\132' >> $f; r=$(( (r * 1103515245 + 12345) % 2147483648 )); [ $((r % 23)) = 0 ] && { n=$(stat -c %s $f 2>/dev/null || echo 0); dd if=/dev/null of=$f bs=1 seek=$((n / 3)) 2>/dev/null; }; [ $((r % 11)) = 0 ] && sync; done) > /dev/null 2>&1 & done; echo PCSTARTED;;
pccheck) M=/mnt/pc273; mkdir -p $M; ck() { checkfs -c $M 2>&1 | tr "\r" "\n" | grep -av "^ *$\|nodes processed" | sed "s/^/     /"; echo "     checkfs exit ${PIPESTATUS[0]}"; }; exec >> $O/pc.txt 2>&1; echo "== cut $3 $(date +%T)"
 for m in $(df | grep -F " $SD" | cut -d' ' -f1); do unmount $m; done
 s0=$(wc -l < /var/log/syslog); mount -t bfs $SD $M || { echo "   MOUNT FAILED"; tail -n +$s0 /var/log/syslog | grep -a bfs | tail -5; exit 1; }
 echo "   mounted; files: $(ls $M | tr '\n' ' ')"; ck
 for f in $M/w*; do [ -f $f ] || continue; sz=$(stat -c %s $f); o=$(tr -d '\132\000' < $f | wc -c | tr -d ' '); z=$(tr -cd '\000' < $f | wc -c | tr -d ' '); echo "   $(basename $f): size $sz, zero bytes $z, other bytes $o"; [ "$z" != 0 ] && tr "\000\132" "Z." < $f | grep -abo "Z*" | grep -a "Z" | awk -F: -v s=$sz '{print "      zeros at " $1 " len " length($2) " (offset mod 4096 = " $1 % 4096 ", end " $1 + length($2) ", size " s ")"}' | head -8; done
 echo "   syslog bfs: $(tail -n +$s0 /var/log/syslog | grep -a 'bfs' | grep -v 'mounted .' | tail -3 | tr '\n' ' ' | cut -c1-300)"; echo "   PANIC lines: $(grep -ac 'PANIC\|ASSERT' /var/log/syslog)"
 [ "$4" = last ] && { unmount $M; echo PCEND; };;
esac
