# sstress.sh <bs> <files> <ops> <cycles>: shrinkstress cycles on a BFS image; stops at the first problem; log ~/tk/ss.out
BS=$1; NF=$2; OPS=$3; CY=$4; cd ~/tk; M=/mnt/ss; mkdir -p $M; O=~/tk/ss.out
log() { echo "$(date +%T) $*" >> $O; sync; }
rm -f ~/tk/ops.txt; dev=/dev/disk/scsi/0/0/0/raw; df | grep -q "scsi/0/0/0" && { log "REFUSED mounted"; exit 1; }; dd if=$dev of=/dev/null bs=1M skip=4095 count=1 2>&1 | grep -q "^1048576" || { log "REFUSED size"; exit 1; }; dd if=$dev of=/dev/null bs=1M skip=4096 count=1 2>&1 | grep -q "^0 bytes\|Invalid\|rror" || { log "REFUSED larger"; exit 1; }
mkfs -t bfs -q -o "block_size $BS" $dev ss > /dev/null 2>&1 || { log "mkfs failed"; exit 1; }
mount -t bfs $dev $M && mkdir $M/d || { log "mount failed"; exit 1; }
log "start bs $BS files $NF ops $OPS cycles $CY bfs $(md5sum /boot/system/add-ons/kernel/file_systems/bfs | cut -c1-8)"
c=1
while [ $c -le $CY ]; do
	F0=$(cat /var/log/syslog /var/log/syslog.1 2>/dev/null | grep -a "PageWriteWrapper\|bfs: \|PANIC" | grep -a -v "General system error\|replay block run" | grep -a -c -v "mounted \"")
	G0=$(cat /var/log/syslog /var/log/syslog.1 2>/dev/null | grep -a -c "PageWriteWrapper.*General system error")
	echo "== cycle $c" >> ~/tk/ops.txt; export SS_LOG=~/tk/ops.txt
	R=$(./shrinkstress run $M/d $NF $((c + ${SS_SEED:-0})) $OPS 2>&1) || { log "cycle $c run FAILED: $R"; break; }
	for u in 1 2 3 4 5 6 7 8 9 10; do unmount $M 2>/dev/null && break; sleep 2; done
	mount -t bfs $dev $M || { log "cycle $c remount failed"; break; }
	V=$(./shrinkstress verify $M/d $NF 2>&1); vr=$?
	checkfs -c $M > ss.checkfs 2>&1; cr=$?
	CK=$(grep -a "could be freed\|not allocated\|already set\|errors" ss.checkfs | tr -s '\t ' ' ' | tr '\n' ',')
	F1=$(cat /var/log/syslog /var/log/syslog.1 2>/dev/null | grep -a "PageWriteWrapper\|bfs: \|PANIC" | grep -a -v "General system error\|replay block run" | grep -a -c -v "mounted \"")
	DI=$(grep -a "double indirect block runs" ss.checkfs | tr -s '\t ' ' ')
	log "cycle $c: $R | $V | checkfs $cr$CK | new errors $((F1-F0)), failed page writes $(($(cat /var/log/syslog /var/log/syslog.1 2>/dev/null | grep -a -c "PageWriteWrapper.*General system error")-G0)) |$DI"
	if [ $vr != 0 ] || [ $cr != 0 ] || [ $((F1-F0)) -gt 0 ] || echo "$CK" | grep -q " [1-9][0-9]* blocks"; then log "PROBLEM at cycle $c"; ./badranges $M/d $NF | grep bad >> $O; break; fi
	c=$((c+1))
done
for u in 1 2 3 4 5 6 7 8 9 10; do unmount $M 2>/dev/null && break; sleep 2; done
log "DONE"
