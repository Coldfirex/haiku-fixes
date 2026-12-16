# imgsoak.sh <seconds per stressor; 0 = only throughput>: 256 MB image in 65536 pieces on the scratch disk
SEC=$1; D=/mnt/zimg; M=/mnt/inner; DEV=/dev/disk/scsi/0/0/0/raw; cd ~/nfix/t; say() { echo "$(date +%T) $*"; }
ck() { checkfs -c $1 2>&1 | grep -a "not allocated\|already set\|could be freed\|rror" | tr -s '\t ' ' ' | tr '\n' ','; }
um() { for u in 1 2 3 4 5 6 7 8 9 10; do unmount $1 2>/dev/null && return 0; sleep 2; done; say "UNMOUNT FAILED $1"; exit 1; }
df | grep -q scsi/0/0/0 && { echo REFUSED mounted; exit 1; }
say "kernel $(md5sum /boot/system/kernel_x86 | cut -c1-8)"; mkfs -t bfs -q -o "block_size 2048" $DEV zimg > /dev/null 2>&1; mkdir -p $D $M; mount -t bfs $DEV $D && mkdir $D/f && ./frag $D/f 65536 > /dev/null 2>&1; I=$D/f/target; say "image $(stat -c %s $I) bytes"
mkfs -t bfs -q -o "block_size 2048" $I inner > /dev/null 2>&1; diskimage unregister $I > /dev/null 2>&1; mount -t bfs $I $M || { say "MOUNT FAILED"; exit 1; }
ms() { echo $(($(date +%s%N)/1000000)); }
for r in 1 2 3 4 5; do a=$(ms); dd if=/dev/zero of=$M/big bs=1M count=100 conv=fsync 2>/dev/null; b=$(ms); um $M; mount -t bfs $I $M; c=$(ms); dd if=$M/big of=/dev/null bs=1M 2>/dev/null; d=$(ms); say "run $r: write 100 MB $((b-a)) ms, read $((d-c)) ms"; rm $M/big; done
[ $SEC = 0 ] || for s in "--filerace 2" "--revio 2 --revio-bytes 40M" "--hdd 2 --hdd-bytes 40M --hdd-opts fsync" "--sync-file 2 --sync-file-bytes 40M" "--iomix 2 --iomix-bytes 40M" "--iomix 2 --iomix-bytes 40M --seed 2" "--iomix 2 --iomix-bytes 40M --seed 3" "--filerace 1 --revio 1 --revio-bytes 30M --hdd 1 --hdd-bytes 30M"; do
	mkdir -p $M/t; timeout $((SEC+120)) stress-ng $s -t ${SEC}s --temp-path $M/t > sng.out 2>&1; r=$?; [ $r = 0 ] || grep -a "fail\|error\|skip\|errno\|completed" sng.out | head -6 | cut -c1-220; sync; a=$(ck $M); rm -rf $M/t; um $M; mount -t bfs $I $M || { say "REMOUNT FAILED"; exit 1; }; say "stress $s: rc $r | $a | after remount: $(ck $M) | page write errors $(grep -a -c PageWriteWrapper /var/log/syslog)"; done
um $M; say "outer: $(ck $D)"; um $D; say SOAKEND
