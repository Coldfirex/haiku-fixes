#!/bin/bash
# kstock109.sh: VM 109, snapshot bfsfz-claude; mount crafted images with the
# stock (installed) bfs, one per boot; screenshot a KDL, roll back after each.
ID=109
S0=/c/Users/Alan/AppData/Local/Temp/claude/ca7dd5780012f1f0/6fd6e46e-2c50-4c23-87e4-b7a3508b9f30/scratchpad
S=/c/Users/Alan/AppData/Local/Temp/claude/s/075058039172/scratchpad
H=/c/Users/Alan/AppData/Local/Temp/claude/s/488868204755/scratchpad/headless
OUT=$S/bfsk/stock109; mkdir -p $OUT
PVE="sh $S0/pve/pve.sh"
VM="timeout 60 sh $S/v109.sh"
SNAP=bfsfz-claude
log() { echo "[$(date +%H:%M:%S)] $*" | tee -a $OUT/log; }
clean() { grep -v "post-quantum\|store now\|pq.html"; }
waittask() {
	local upid; upid=$(echo "$1" | grep -o 'UPID:[^"]*'); [ -z "$upid" ] && return 1
	local enc; enc=$(printf %s "$upid" | sed 's/:/%3A/g')
	for i in $(seq 1 120); do r=$($PVE GET /nodes/pve/tasks/$enc/status)
		echo "$r" | grep -q '"status":"stopped"' && { echo "$r" | grep -q '"exitstatus":"OK"'; return; }; sleep 2; done; return 1
}
waitssh() { for i in $(seq 1 $1); do $VM true 2>/dev/null && return 0; sleep 2; done; return 1; }
shot() { for t in 1 2 3 4 5; do sh $H/snapvm.sh $ID $OUT/$1.jpg >/dev/null 2>&1 && { log "screenshot $1"; return; }; sleep 3; done; log "screenshot $1 FAILED"; }
rollback() {
	$PVE POST /nodes/pve/qemu/$ID/status/stop >/dev/null; sleep 10
	r=$($PVE POST /nodes/pve/qemu/$ID/snapshot/$SNAP/rollback); waittask "$r" && log "rolled back" || log "ROLLBACK FAILED"
	r=$($PVE POST /nodes/pve/qemu/$ID/status/start); waittask "$r"; sleep 30; waitssh 40 && log "up again"
}
vga() {
	$PVE POST /nodes/pve/qemu/$ID/status/stop >/dev/null; sleep 10
	$PVE PUT /nodes/pve/qemu/$ID/config -d vga=std >/dev/null && log "vga=std set"
	r=$($PVE POST /nodes/pve/qemu/$ID/status/start); waittask "$r"; sleep 30; waitssh 60 && log "up with vga=std"
}
$VM 'sync; sync' 2>/dev/null
r=$($PVE POST /nodes/pve/qemu/$ID/snapshot -d snapname=$SNAP -d description=nvmm-audit-bfs-fuzz); waittask "$r" && log "snapshot $SNAP made" || { log "snapshot FAILED"; exit 1; }
for img in "$@"; do
	vga
	log "=== stock: $img"
	timeout 400 sh $S/v109.sh "sh ~/bfsk/kt.sh $img" 2>&1 | clean > $OUT/$(basename $img).txt
	tail -n 3 $OUT/$(basename $img).txt | tee -a $OUT/log
	if $VM true 2>/dev/null; then log "$img: alive"; $VM 'tail -n 30 /var/log/syslog | grep -i "bfs\|panic\|invalid"' 2>&1 | clean | tail -n 8 >> $OUT/log
	else log "$img: VM NOT ANSWERING"; shot $(basename $img)-kdl; fi
	rollback
done
log "stock part done; snapshot $SNAP kept"
