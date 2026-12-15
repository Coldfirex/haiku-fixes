# fin108.sh: VM 108: check round 5's disk, rounds 5-12, then the saved damaged images
S=/c/Users/Alan/AppData/Local/Temp/claude/s/075058039172/scratchpad; S0=/c/Users/Alan/AppData/Local/Temp/claude/ca7dd5780012f1f0/6fd6e46e-2c50-4c23-87e4-b7a3508b9f30/scratchpad; cd $S/bfsidx; HK=$S0/hf/fuzz/bfs/kernel
V() { timeout ${T:-60} sh $S/vm8.sh "$1" 2>&1 | grep -v "post-quantum\|store now\|pq.html"; }
for a in 1 2 3 4; do sleep 45; ok=0; for j in 1 2 3 4 5; do timeout 15 sh $S/vm8.sh true 2>/dev/null && { ok=1; break; }; sleep 3; done; [ $ok = 1 ] && break; echo "boot without network, reset"; sh $S0/pve/pve.sh POST /nodes/pve/qemu/108/status/reset > /dev/null; done; [ $ok = 1 ] || { echo "VM 108 DOWN"; exit 1; }
G=$(for f in 0 1 2 3 4 5; do awk -v f=$f '$1=="G" && $2==f && NF==3 {v=$3} END {printf "%d ", v}' guard108-5.txt; done)
echo "first round 5: $(T=200 V "md5sum /boot/system/add-ons/kernel/file_systems/bfs | cut -c1-8; mkdir -p /mnt/cr; mount -t bfs /dev/disk/scsi/0/0/0/raw /mnt/cr; cd ~/tk; ./crashcheck /mnt/cr/d $G; checkfs -c /mnt/cr > cr.ck 2>&1; echo checkfs rc \$?; unmount /mnt/cr && echo unmounted" | tr '\n' ' ')"
sh crash108b.sh 12; grep -a "^round\|crashcheck\|checkfs rc\|DOWN\|setup\|without network\|CRASH-DONE" crash108b.txt | cut -c1-70; grep -q CRASH-DONE crash108b.txt || exit 1
V "mkdir -p ~/bfsk/img"; cat $S/bfsk/r6/all.tgz | T=200 V "tar xzf - -C ~/bfsk/img"; cat $S/bfsk/rr.tgz | V "tar xzf - -C ~/bfsk/img"; for f in kt.sh kmkfs.sh build.sh; do cat $HK/$f | V "cat > ~/bfsk/$f"; done
sh kr6x64.sh; echo FIN108-DONE
