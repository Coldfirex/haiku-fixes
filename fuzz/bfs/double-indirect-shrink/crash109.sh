# crash109.sh <rounds>: after the X-only run, install Y+X, then hard resets during the stress on VM 109's 4 GB scratch disk
S=/c/Users/Alan/AppData/Local/Temp/claude/s/075058039172/scratchpad; S0=/c/Users/Alan/AppData/Local/Temp/claude/ca7dd5780012f1f0/6fd6e46e-2c50-4c23-87e4-b7a3508b9f30/scratchpad
cd $S/bfsidx; O=crashY.txt; : > $O; D=/dev/disk/scsi/0/0/0/raw
V() { timeout ${T:-60} sh $S/v109.sh "$1" 2>&1 | grep -v "post-quantum\|store now\|pq.html"; }
up() { sleep 45; for j in $(seq 1 60); do timeout 15 sh $S/v109.sh true 2>/dev/null && return 0; sleep 3; done; echo "VM DOWN" >> $O; exit 1; }
for i in $(seq 1 160); do grep -q HW-DONE ss109xonly.txt 2>/dev/null && break; sleep 15; done
grep -q HW-DONE ss109xonly.txt || { echo "xonly not finished" >> $O; exit 1; }
V "cd ~/tk/src && patch -R -p1 < ../VW.diff && patch -p1 < ../Y.diff; grep -c 'claimed the freed runs\|nothing else would know' src/add-ons/kernel/file_systems/bfs/Inode.cpp" >> $O
V "rm -f ~/tk/bx.out; (nohup sh ~/tk/bx.sh 9016 > /dev/null 2>&1 &); echo building" >> $O
for i in $(seq 1 60); do sleep 10; V "cat ~/tk/bx.out" | grep -q BXDONE && break; done
V "tail -n 3 ~/tk/bx.out; sync; sync" >> $O
sh $S0/pve/pve.sh POST /nodes/pve/qemu/109/status/reset > /dev/null; up
V "md5sum /boot/system/add-ons/kernel/file_systems/bfs | cut -c1-8" >> $O
r=1
while [ $r -le $1 ]; do
	case $((r % 3)) in 0) BS=4096;; 1) BS=1024;; 2) BS=2048;; esac
	N=$((12 + (r * 7) % 17))
	V "df | grep -q 'scsi/0/0/0' && { echo REFUSED mounted; exit 1; }; dd if=$D of=/dev/null bs=1M skip=4095 count=1 2>&1 | grep -q '^1048576' || { echo REFUSED size; exit 1; }; dd if=$D of=/dev/null bs=1M skip=4096 count=1 2>&1 | grep -q '^0 bytes\|Invalid\|rror' || { echo REFUSED larger; exit 1; }; mkfs -t bfs -q -o 'block_size $BS' $D cr > /dev/null 2>&1 && mkdir -p /mnt/cr && mount -t bfs $D /mnt/cr && mkdir /mnt/cr/d && sync && echo READY" > crash.setup
	grep -q READY crash.setup || { echo "round $r setup: $(cat crash.setup)" >> $O; break; }
	(timeout $((N + 8)) sh $S/v109.sh "cd ~/tk; env SS_GUARD=1 ./ssg run /mnt/cr/d 6 $((9000 + r)) 10000000" > guard$r.txt 2>/dev/null &)
	sleep $N
	sh $S0/pve/pve.sh POST /nodes/pve/qemu/109/status/reset > /dev/null; up
	G=$(for f in 0 1 2 3 4 5; do awk -v f=$f '$1=="G" && $2==f && NF==3 {v=$3} END {printf "%d ", v}' guard$r.txt; done)
	echo "round $r bs $BS reset after ${N}s, $(grep -c '^G' guard$r.txt) reports, synced: $G" >> $O
	T=200 V "mkdir -p /mnt/cr; mount -t bfs $D /mnt/cr && echo mounted; cd ~/tk; ./crashcheck /mnt/cr/d $G; checkfs -c /mnt/cr > cr.ck 2>&1; echo checkfs rc \$?; grep -a 'not allocated\|already set\|could be freed\|rror' cr.ck | tr -s '\t ' ' ' | tr '\n' ','; echo; grep -a 'bfs: \|PANIC' /var/log/syslog | grep -a -v 'mounted \"' | tail -n 3; ./ssg run /mnt/cr/d 6 77 2000; unmount /mnt/cr && echo unmounted" >> $O
	r=$((r+1))
done
echo "CRASH-DONE" >> $O
