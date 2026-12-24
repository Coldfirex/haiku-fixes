#!/bin/bash
# go6.sh <vmid> [steps...]: #1962 review fixes under QEMU blkdebug. Waits
# for the VM to be released (my #1718 kick run on 109), checks stock 3596,
# books, runs jublk6.sh, releases.
ID=$1; shift
STEPS=${*:-snap build install:ust blk:ust:C install:ucf blk:ucf:C blk:ucf:A finish argscheck}
CO=<coord>/t15585/COORDINATION.md
SP=<scratchpad>
L=$SP/jr/go6-$ID.log; : > $L
cd $SP/jr || exit 1
log() { echo "$(date +%H:%M:%S) $*" | tee -a $L; }
case $ID in 109) K=kernel_x86; KS=0433ef4d;; 108) K=kernel_x86_64; KS=b661f318;; *) exit 9;; esac
for i in $(seq 1 240); do grep "VM $ID \(BOOKED\|RELEASED\)" $CO | tail -1 | grep -q RELEASED && break; sleep 30; done
grep "VM $ID \(BOOKED\|RELEASED\)" $CO | tail -1 | grep -q RELEASED || { log "VM $ID not released in 2 h"; exit 1; }
sleep 20
o=$(timeout 60 sh $SP/headless/vm$ID.sh "md5sum /boot/system/$K | cut -c1-8; ps | grep -c '[j]am \|[s]tress-ng\|[g]cc '" 2>/dev/null | grep -v "WARNING\|post-quantum\|vulnerable\|upgraded" | tr '\n' ' ')
log "VM $ID: $o"; [ "$o" = "$KS 0 " ] || { log "not stock 3596 or busy"; exit 1; }
ssh -i $HOME/.ssh/proxmox_root_ed25519 -o IdentitiesOnly=yes -o BatchMode=yes root@<lan> "qm listsnapshot $ID; qm config $ID | grep '^args' | grep -vxc 'args: -drive file=/var/lib/vz/images/108/nvme-test.raw,if=none,id=nvmtest,format=raw -device nvme,serial=nvmtest01,drive=nvmtest'" > /tmp/go6snap.txt 2>/dev/null
grep -v "current\|pre-base-update" /tmp/go6snap.txt | grep -q "\->" && { log "other snapshot on $ID"; exit 1; }
[ "$(tail -1 /tmp/go6snap.txt)" = 0 ] || { log "VM $ID has args"; exit 1; }
echo "- $(date '+%Y-%m-%d %H:%M') bfs-reset: VM $ID BOOKED ~1 h 30 min (asked alan-6b, perf-scaling, pr-watch): #1962 review fixes, blkdebug case C (fsync during the failing flush), own snapshot ioe6-claude, test NVMe drive + serial, rollback." >> $CO
log "booked; steps: $STEPS"
bash jublk6.sh $ID $STEPS >> $L 2>&1
if grep -q "snapshot deleted" $L && grep -q "args restored" $L; then
	echo "- $(date '+%Y-%m-%d %H:%M') bfs-reset: VM $ID RELEASED: #1962 blkdebug case C done; rolled back, snapshot deleted, args restored." >> $CO
	log "released"
else log "RUN STOPPED EARLY: VM $ID still booked, needs cleanup"; fi
log "GO6-DONE"
