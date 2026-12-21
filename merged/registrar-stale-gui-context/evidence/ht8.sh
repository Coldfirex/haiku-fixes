#!/bin/bash
# dbg.sh <vmid>: shutdown hang after an app_server restart: collect state.
set -u
ID=$1
S=/c/Users/Alan/AppData/Local/Temp/claude/ca7dd5780012f1f0/6fd6e46e-2c50-4c23-87e4-b7a3508b9f30/scratchpad
H=/c/Users/Alan/AppData/Local/Temp/claude/s/488868204755/scratchpad/headless
D=/c/Users/Alan/AppData/Local/Temp/claude/s/488868204755/scratchpad/sdhang
VM="timeout 150 sh $H/vm$ID.sh"
PVE="sh $S/pve/pve.sh"
SNAP=sdfix-claude
MODE=${MODE:-v2}
OUT=$D/run-$ID-$MODE-$(date +%H%M); mkdir -p $OUT
log() { echo "[$(date +%H:%M:%S)] $*" | tee -a $OUT/log; }
clean() { grep -v "post-quantum\|store now\|pq.html"; }
waittask() {
	local upid; upid=$(echo "$1" | grep -o 'UPID:[^"]*'); [ -z "$upid" ] && return 1
	local enc; enc=$(printf %s "$upid" | sed 's/:/%3A/g')
	for i in $(seq 1 120); do r=$($PVE GET /nodes/pve/tasks/$enc/status)
		echo "$r" | grep -q '"status":"stopped"' && { echo "$r" | grep -q '"exitstatus":"OK"'; return; }; sleep 2; done; return 1
}
waitssh() { for i in $(seq 1 $1); do $VM true 2>/dev/null && return 0; sleep 2; done; return 1; }
key() { for k in "$@"; do $PVE PUT /nodes/pve/qemu/$ID/sendkey -d key=$k >/dev/null; sleep 0.3; done; }
shot() { key shift; sleep 1; sh $H/snapvm.sh $ID $OUT/$1.jpg >/dev/null 2>&1 && log "screenshot $1" || log "screenshot $1 FAILED"; }
marker() { $VM '(sleep 999998 </dev/null >/dev/null 2>&1 &) ; sync' 2>/dev/null; }
rebooted() { ! $VM 'ps | grep -q "sleep 99999[8]"'; }
alive() { $VM true 2>/dev/null && ! rebooted && echo yes || echo NO; }
reg() { $VM 'md5sum < /boot/system/servers/registrar' 2>&1 | clean | cut -c1-8; }
finish() {
	$PVE POST /nodes/pve/qemu/$ID/status/stop >/dev/null; sleep 10
	r=$($PVE POST /nodes/pve/qemu/$ID/snapshot/$SNAP/rollback); waittask "$r" && log "rolled back"
	r=$($PVE DELETE /nodes/pve/qemu/$ID/snapshot/$SNAP); waittask "$r" && log "snapshot deleted"
	r=$($PVE POST /nodes/pve/qemu/$ID/status/start); waittask "$r"; sleep 30; waitssh 30 && log "up on stock"
	$VM 'rm -rf ~/sdfix ~/sdbt; ls ~/sdfix ~/sdbt 2>&1; md5sum /boot/system/servers/registrar; uptime' 2>&1 | clean | tee -a $OUT/log; log "=== done"; exit 0
}
# shutdown -r and judge; $1 = label
sdr() {
	marker; $VM '(shutdown -r </dev/null >/dev/null 2>&1 &)'
	sleep 60
	if waitssh 30 && rebooted; then log "$1: shutdown -r REBOOTED"; sleep 20; return 0; fi
	log "$1: shutdown -r HUNG"; shot $1-hung
	$VM 'ps | grep "servers/registrar" | awk "{print \$2}" | xargs ~/sdbt/bt' 2>&1 | clean > $OUT/$1-bt.txt
	r=$($PVE POST /nodes/pve/qemu/$ID/status/reset); waittask "$r"; sleep 30; waitssh 30; sleep 20; return 1
}
killas() { $VM 'kill -9 $(ps | grep "servers/app_[s]erver" | awk "{print \$2}")' 2>&1 | clean; sleep 10; log "app_server restarted: $($VM 'ps | grep "servers/app_[s]erver" | awk "{print \$2}"' 2>&1 | clean)"; }
confirm() { # shutdown -a, screenshot, Esc
	marker; $VM '(shutdown -a </dev/null >/dev/null 2>&1 &)'; sleep 6; shot $1; key esc; sleep 6; log "$1: Esc, still up: $(alive)"
}

log "=== stale GUI context fix test ($MODE) VM $ID"
$VM 'test -f ~/sdfix/haiku-sdfix.hpkg && test -x ~/sdbt/bt' || { log "missing files"; exit 1; }
$VM sync
r=$($PVE POST /nodes/pve/qemu/$ID/snapshot -d snapname=$SNAP -d vmstate=0 -d description=sdfix); waittask "$r" || { log "snapshot failed"; exit 1; }
log "snapshot taken; stock registrar $(reg)"
$VM "pkgman install -y ~/sdfix/haiku-sdfix.hpkg 2>&1 | tail -1; sync" 2>&1 | clean | tee -a $OUT/log
sdr 0-install || finish
log "registrar now $(reg) (fixed build $($VM 'md5sum < ~/sdfix/registrar' 2>&1 | clean | cut -c1-8))"
# 4. after an app_server restart (with a shutdown before it), an app that
# does not quit: StyledEdit with unsaved text shows its save alert
dirtyse() {
	$VM '(/boot/system/apps/StyledEdit </dev/null >/dev/null 2>&1 &)'
	sleep 8; key a b c; sleep 1; shot $1-dirty
}
case4() {
	confirm 4-confirm-before
	killas
	dirtyse 4
	sdr 4-dirty-after-restart
}
if [ $MODE = v1 ]; then
	case4
	finish
fi
# 1. the failing case: shutdown started (cancelled) first, then app_server restart
confirm 1-confirm-before
killas
sdr 1-after-restart
# 2. app_server restart with no shutdown before: the GUI must still work
killas
confirm 2-confirm-on-new-server
sdr 2-after-restart
# 3. plain desktop shutdown -r still shows the GUI path and reboots twice
confirm 3-confirm
sdr 3-plain
# 4. see above
case4
# 5. desktop, no restart: the save alert still blocks the shutdown, Esc keeps
# StyledEdit and the system
dirtyse 5
marker; $VM '(shutdown </dev/null >/dev/null 2>&1 &)'; sleep 10; shot 5-savealert
key esc; sleep 8; log "5: Esc on the save alert, still up: $(alive), StyledEdit: $($VM 'ps | grep -c "[S]tyledEdit"' 2>&1 | clean)"
$VM 'for t in $(ps | grep "[S]tyledEdit" | awk "{print \$2}"); do kill -9 $t; done' 2>&1 | clean
finish
