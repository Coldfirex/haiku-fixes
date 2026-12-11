#!/bin/bash
# Review-round retests (PRs 1204-1208, 1219) on one VM: phase 1 with the
# installed tcp module, then in snapshot rv-tcp-test with the fixed tcp
# module (PR 1204's kernel change, built earlier) in non-packaged; then
# roll back and delete the snapshot. $1 = 108 | 109.
S=/c/Users/Alan/AppData/Local/Temp/claude/ca7dd5780012f1f0/6fd6e46e-2c50-4c23-87e4-b7a3508b9f30/scratchpad
D=/c/Users/Alan/AppData/Local/Temp/claude/s/924468967290/scratchpad/rv
N=$1; PVE=$S/pve/pve.sh; SNAP=rv-tcp-test; O=$D/results-$N.txt
if [ $N = 108 ]; then VM=$S/vm.sh; ARCHS="x86_64"; MOD='~/tcp64/tcp'
else VM=$S/vm109.sh; ARCHS="gcc2 x86"; MOD='~/abt/tcp-fixed'; fi
r() { timeout ${T:-300} $VM "$1" 2>&1 < /dev/null | grep -v 'WARN\|vulner\|upgraded'; }
log() { echo "$(date +%T) $*" >> $O; }
waitboot() { sleep 40; for k in $(seq 1 60); do timeout 15 $VM true >/dev/null 2>&1 </dev/null && { sleep 15; return 0; }; sleep 5; done; return 1; }
snapcount() { $PVE GET /nodes/pve/qemu/$N/snapshot | grep -c "\"name\":\"$SNAP\""; }
: > $O; log "start"
for a in $ARCHS; do echo "################ phase 1, $a" >> $O; T=3000 r "bash ~/rv/rv.sh phase1 $a" >> $O; done
r "test -f $MOD && echo ready" | grep -q ready || { log "module missing; stopping"; exit 1; }
r sync >/dev/null
[ "$(snapcount)" = 0 ] || { log "snapshot exists; stopping"; exit 1; }
$PVE POST /nodes/pve/qemu/$N/snapshot --data-urlencode "snapname=$SNAP" --data-urlencode "description=PR review-round tcp module test (Claude mc-d245a2, 2026-12-11); delete after" --data-urlencode "vmstate=0" >/dev/null
for k in $(seq 1 30); do [ "$(snapcount)" = 1 ] && break; sleep 10; done
[ "$(snapcount)" = 1 ] || { log "snapshot missing; stopping"; exit 1; }; sleep 15; log "snapshot taken"
r "mkdir -p /boot/system/non-packaged/add-ons/kernel/network/protocols && cp $MOD /boot/system/non-packaged/add-ons/kernel/network/protocols/tcp && sync && echo installed fixed tcp module" >> $O
r '(sleep 1; shutdown -r) >/dev/null 2>&1 &' >/dev/null
if waitboot; then
	for a in $ARCHS; do echo "################ phase 2 (fixed tcp module), $a" >> $O; T=4000 r "bash ~/rv/rv.sh phase2 $a" >> $O; done
else log "no boot with the fixed module"; fi
log "rolling back"; $PVE POST /nodes/pve/qemu/$N/status/stop >/dev/null; sleep 20
$PVE POST /nodes/pve/qemu/$N/snapshot/$SNAP/rollback >/dev/null; sleep 40
$PVE POST /nodes/pve/qemu/$N/status/start >/dev/null
if waitboot; then log "after rollback: $(r 'ls /boot/system/non-packaged/add-ons/kernel/network/protocols/tcp 2>&1 | head -1')"; $PVE DELETE /nodes/pve/qemu/$N/snapshot/$SNAP >/dev/null; sleep 20; log "snapshot left: $(snapcount); snapshots: $($PVE GET /nodes/pve/qemu/$N/snapshot | grep -o '"name":"[^"]*"' | tr '\n' ' ')"
else log "VM did not boot after rollback; snapshot kept"; fi
log "done"
