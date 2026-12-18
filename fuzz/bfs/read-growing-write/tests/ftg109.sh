# ftg109.sh <name> <rounds>: VM 109 sata0 scratch (scsi/0/0/0): mkfs, ftg 60 s per round, then the append cost; checkfs.
DEV=/dev/disk/scsi/0/0/0/raw; M=/boot/home/mnt-rg; cd ~/b127/out; mkdir -p $M
df | grep -q "scsi/0/0/0" && { echo "SCRATCH MOUNTED, REFUSED"; exit 1; }
echo "$1: kernel $(md5sum /boot/system/kernel_x86 | cut -c1-8), bfs $(md5sum /boot/system/add-ons/kernel/file_systems/bfs | cut -c1-8), ftg $(md5sum ftg | cut -c1-8)"
mkfs -t bfs -q $DEV rgtest > /dev/null 2>&1 || { echo "MKFS FAILED"; exit 1; }; mount -t bfs $DEV $M || { echo NOMOUNT; exit 1; }
for r in $(seq 1 $2); do ./ftg $M 60 > g-$1-$r.txt 2>&1; echo "$1 ftg round $r: rc $? $(tail -1 g-$1-$r.txt)"; grep -m3 "round" g-$1-$r.txt | grep -v "^rounds" | sed 's/^/   /'; done
(t0=$(date +%s); for i in $(seq 1 4000); do dd if=/dev/zero bs=64k count=1 2>/dev/null >> $M/app; done; echo "appends: $(( $(date +%s) - t0 )) s") & (t0=$(date +%s); n=0; while [ $(( $(date +%s) - t0 )) -lt 20 ]; do cat $M/app > /dev/null 2>&1; n=$((n+1)); done; echo "reads of the growing file in 20 s: $n") ; wait
t0=$(date +%s); for i in $(seq 1 4000); do dd if=/dev/zero bs=64k count=1 2>/dev/null >> $M/app2; done; echo "appends without readers: $(( $(date +%s) - t0 )) s"
checkfs -c $M > ck.txt 2>&1; c=$?; tr '\r' '\n' < ck.txt | grep -v 'nodes processed'; echo "checkfs rc $c"; unmount $M
echo "FTG $1 END"
