#!/bin/bash
# goctd.sh <vmid> [steps...]: checkfs Done() follow-up under QEMU blkdebug. Waits for
# the VM to be released (on 109: alan-6b's line "t331 done; ~/b331 removed"),
# checks stock 3596, books, runs jctd.sh, releases.
ID=$1; shift
STEPS=${*:-snap build install:cs ci:cs install:cf ci:cf finish argscheck}
CO=<coord>/t15585/COORDINATION.md
SP=<scratchpad>
L=$SP/jr/goctd-$ID.log; : > $L
cd $SP/jr || exit 1
log() { echo "$(date +%H:%M:%S) $*" | tee -a $L; }
case $ID in 109) K=kernel_x86; KS=0433ef4d;; 108) K=kernel_x86_64; KS=b661f318;; *) exit 9;; esac
[ $ID = 109 ] && { for i in $(seq 1 480); do grep -q "t331 done; ~/b331 removed" $CO && break; sleep 30; done; grep -q "t331 done; ~/b331 removed" $CO || { log "no t331 done line in 4 h"; exit 1; }; }
for i in $(seq 1 240); do grep "VM $ID \(BOOKED\|RELEASED\)" $CO | tail -1 | grep -q RELEASED && break; sleep 30; done
grep "VM $ID \(BOOKED\|RELEASED\)" $CO | tail -1 | grep -q RELEASED || { log "VM $ID not released in 2 h"; exit 1; }
sleep 20
o=$(timeout 60 sh $SP/headless/vm$ID.sh "md5sum /boot/system/$K | cut -c1-8; ps | grep -c '[j]am \|[s]tress-ng\|[g]cc '" 2>/dev/null | grep -v "WARNING\|post-quantum\|vulnerable\|upgraded" | tr '\n' ' ')
log "VM $ID: $o"; [ "$o" = "$KS 0 " ] || { log "not stock 3596 or busy"; exit 1; }
ssh -i $HOME/.ssh/proxmox_root_ed25519 -o IdentitiesOnly=yes -o BatchMode=yes root@<lan> "qm listsnapshot $ID; qm config $ID | grep '^args' | grep -vxc 'args: -drive file=/var/lib/vz/images/108/nvme-test.raw,if=none,id=nvmtest,format=raw -device nvme,serial=nvmtest01,drive=nvmtest'" > /tmp/goctdsnap-$ID.txt 2>/dev/null
grep -v "current\|pre-base-update" /tmp/goctdsnap-$ID.txt | grep -q "\->" && { log "other snapshot on $ID"; exit 1; }
[ "$(tail -1 /tmp/goctdsnap-$ID.txt)" = 0 ] || { log "VM $ID has args"; exit 1; }
echo "- $(date '+%Y-%m-%d %H:%M') bfs-reset: VM $ID BOOKED ~1 h 30 min (agreed with alan-6b): CheckVisitor transaction.Done() follow-up of #1959, blkdebug checkfs test, build on the VM, own snapshot ctd-claude, 20 GiB test NVMe drive, test NVMe drive + serial, rollback." >> $CO
log "booked; steps: $STEPS"
bash jctd.sh $ID $STEPS >> $L 2>&1
if grep -q "snapshot deleted" $L && grep -q "args restored" $L; then
	echo "- $(date '+%Y-%m-%d %H:%M') bfs-reset: VM $ID RELEASED: checkfs Done() blkdebug test done; rolled back, snapshot deleted, args restored." >> $CO
	log "released"
else log "RUN STOPPED EARLY: VM $ID still booked, needs cleanup"; fi
log "GOCTD-DONE"
