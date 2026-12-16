#!/bin/bash
# ht6.sh <vmid> [archs]: all three fixes together (needs build6.sh first).
# A. stock desktop: shutdown -a + Esc, and shutdown with a dirty StyledEdit + Esc (control)
# B. install test package (fixed registrar + launch_daemon), reboot
# C. fixed desktop: same two GUI cancels, then a real power off
# D. headless (user_launch) + settings/launch registrar override:
#    boot, GUI tools with the fixed libbe, shutdown -r, power off
# then rollback, delete snapshot, remove ~/hl6.
set -u
ID=$1
S=/c/Users/Alan/AppData/Local/Temp/claude/ca7dd5780012f1f0/6fd6e46e-2c50-4c23-87e4-b7a3508b9f30/scratchpad
H=/c/Users/Alan/AppData/Local/Temp/claude/s/488868204755/scratchpad/headless
C=/c/Users/Alan/AppData/Local/Temp/claude/s/488868204755/scratchpad/combo
VM="timeout 120 sh $H/vm$ID.sh"
PVE="sh $S/pve/pve.sh"
SNAP=combo-claude
case $ID in 108) ARCHS="x86_64";; 109) ARCHS="x86_gcc2 x86";; esac
OUT=$C/results-$ID; mkdir -p $OUT
log() { echo "[$(date +%H:%M:%S)] $*" | tee -a $OUT/ht.log; }
clean() { grep -v "post-quantum\|store now\|pq.html"; }
waittask() {
	local upid; upid=$(echo "$1" | grep -o 'UPID:[^"]*')
	[ -z "$upid" ] && { log "no UPID in: $1"; return 1; }
	local enc; enc=$(printf %s "$upid" | sed 's/:/%3A/g')
	for i in $(seq 1 120); do
		r=$($PVE GET /nodes/pve/tasks/$enc/status)
		echo "$r" | grep -q '"status":"stopped"' && {
			echo "$r" | grep -q '"exitstatus":"OK"' && return 0
			log "task failed: $r"; return 1; }
		sleep 2
	done
	log "task timeout $upid"; return 1
}
waitssh() { for i in $(seq 1 $1); do $VM true 2>/dev/null && return 0; sleep 2; done; return 1; }
vmstatus() { $PVE GET /nodes/pve/qemu/$ID/status/current | grep -o '"status":"[a-z]*"' | cut -d'"' -f4; }
key() { for k in "$@"; do $PVE PUT /nodes/pve/qemu/$ID/sendkey -d key=$k >/dev/null; sleep 0.3; done; }
shot() { key shift; sleep 1; sh $H/snapvm.sh $ID $OUT/$1.jpg >/dev/null 2>&1 && log "screenshot $1" || log "screenshot $1 FAILED"; }
startvm() { r=$($PVE POST /nodes/pve/qemu/$ID/status/start); waittask "$r"; sleep 30; waitssh 30; }
finish() {
	$PVE POST /nodes/pve/qemu/$ID/status/stop >/dev/null; sleep 10
	r=$($PVE POST /nodes/pve/qemu/$ID/snapshot/$SNAP/rollback); waittask "$r" && log "rolled back"
	r=$($PVE DELETE /nodes/pve/qemu/$ID/snapshot/$SNAP); waittask "$r" && log "snapshot deleted"
	startvm && log "up on stock" || log "NO SSH after rollback"
	$VM 'rm -rf ~/hl6; ls ~/hl6 2>&1; ls /boot/system/settings/launch /boot/system/settings/user_launch 2>&1; md5sum /boot/system/servers/registrar /boot/system/servers/launch_daemon; uptime' 2>&1 | clean | tee -a $OUT/ht.log
	log "=== done"; exit 0
}
marker() { $VM '(sleep 999998 </dev/null >/dev/null 2>&1 &) ; sync' 2>/dev/null; }
rebooted() { ! $VM 'ps | grep -q "sleep 99999[8]"'; }
reboot_wait() { # 0 rebooted+up, 1 no ssh, 2 not rebooted
	marker
	$VM '(shutdown -r </dev/null >/dev/null 2>&1 &)'
	sleep 60; waitssh 30 || return 1
	rebooted && { sleep 20; return 0; }
	return 2
}
alive() { $VM 'true' 2>/dev/null && ! rebooted && echo yes || echo NO; }
state() {
	$VM 'echo ==uptime; uptime; echo ==md5; md5sum /boot/system/servers/registrar /boot/system/servers/launch_daemon ~/hl6/registrar ~/hl6/launch_daemon; echo ==ps; ps | grep -i "registrar\|app_server\|Tracker\|Deskbar\|launch_daemon\|consoled\|StyledEdit" | grep -v grep; echo ==settings; for f in /boot/system/settings/launch/* /boot/system/settings/user_launch/*; do echo "-- $f"; cat $f; done 2>&1; echo ==registrar-job; launch_roster info x-vnd.haiku-registrar' 2>&1 | clean > $OUT/$1.txt
}

# GUI cancel checks on the desktop; $1 = label
gui() {
	marker
	# 1. shutdown -a: the registrar's own confirm alert, Esc = Cancel
	$VM '(shutdown -a > ~/hl6/sd-a.out 2>&1; echo rc=$? >> ~/hl6/sd-a.out) </dev/null >/dev/null 2>&1 &'
	sleep 6; shot $1-a1-confirm
	key esc; sleep 8
	log "$1 confirm+Esc: still up and not rebooted: $(alive); shutdown -a said: $($VM 'cat ~/hl6/sd-a.out' 2>&1 | clean | tr '\n' ' ')"
	shot $1-a2-after
	# 2. dirty StyledEdit, shutdown, its save alert, Esc = Cancel
	$VM '(/boot/system/apps/StyledEdit </dev/null >/dev/null 2>&1 &)'
	sleep 6; key a b c; sleep 1; shot $1-b1-dirty
	$VM '(shutdown > ~/hl6/sd-b.out 2>&1; echo rc=$? >> ~/hl6/sd-b.out) </dev/null >/dev/null 2>&1 &'
	sleep 8; shot $1-b2-savealert
	key esc; sleep 1; shot $1-b3-aborted
	sleep 10
	log "$1 StyledEdit+Esc: still up and not rebooted: $(alive); StyledEdit running: $($VM 'ps | grep -c "[S]tyledEdit"' 2>&1 | clean); shutdown said: $($VM 'cat ~/hl6/sd-b.out' 2>&1 | clean | tr '\n' ' ')"
	shot $1-b4-after
	state $1
	$VM 'for t in $(ps | grep "[S]tyledEdit" | awk "{print \$2}"); do kill -9 $t; done; sleep 1; ps | grep -c "[S]tyledEdit"' 2>&1 | clean | sed 's/^/StyledEdit left after kill: /' | tee -a $OUT/ht.log
}

log "=== combined test VM $ID ($ARCHS) start"
$VM 'uptime; ls -l ~/hl6' 2>&1 | clean | tee -a $OUT/ht.log
$VM 'test -f ~/hl6/haiku-hl6.hpkg' || { log "no test package; stop"; exit 1; }
$VM sync
$PVE GET /nodes/pve/qemu/$ID/snapshot | grep -q "\"name\":\"$SNAP\"" && { r=$($PVE DELETE /nodes/pve/qemu/$ID/snapshot/$SNAP); waittask "$r"; }
r=$($PVE POST /nodes/pve/qemu/$ID/snapshot -d snapname=$SNAP -d vmstate=0 -d description=combo-test)
waittask "$r" || { log "snapshot failed; stop"; exit 1; }
log "snapshot taken"

# app_server killed under a running desktop, then shutdown -r; $1 = label
crash() {
	marker
	$VM 'kill -9 $(ps | grep "servers/app_[s]erver" | awk "{print \$2}")' 2>&1 | clean
	sleep 8
	state $1-killed
	log "$1: app_server count after kill -9: $($VM 'ps | grep -c "servers/app_[s]erver"' 2>&1 | clean)"
	shot $1-killed
	$VM '(shutdown -r </dev/null >/dev/null 2>&1 &)'
	sleep 60
	if waitssh 30 && rebooted; then log "$1: shutdown -r after app_server kill: REBOOTED"; sleep 20
	else
		log "$1: shutdown -r after app_server kill: HUNG (not rebooted 60 s later)"
		$VM 'ps | grep -i "registrar\|shutdown\|launch_daemon\|app_server"' 2>&1 | clean > $OUT/$1-hung.txt
		shot $1-hung
		r=$($PVE POST /nodes/pve/qemu/$ID/status/reset); waittask "$r"; sleep 30
		waitssh 30 && log "$1: hard reset, back up" || { log "$1: no ssh after reset"; finish; }
		sleep 20
	fi
}

# A. stock desktop control
gui A-stock
[ -n "${EXTRA:-}" ] && crash A2-stock

# B. install
$VM "pkgman install -y ~/hl6/haiku-hl6.hpkg 2>&1 | tail -2; sync" 2>&1 | clean | tee -a $OUT/ht.log
reboot_wait; rc=$?
[ $rc = 0 ] || { log "B: rc $rc after install reboot: stop"; shot B-fail; finish; }
state B-installed
$VM '[ "$(md5sum < /boot/system/servers/registrar)" = "$(md5sum < ~/hl6/registrar)" ] && [ "$(md5sum < /boot/system/servers/launch_daemon)" = "$(md5sum < ~/hl6/launch_daemon)" ]' && log "B: fixed registrar + launch_daemon installed and booted" || log "B: WARNING md5 mismatch"

# C. fixed desktop
gui C-fixed
if [ -n "${EXTRA:-}" ]; then
	crash C2-fixed
	$VM '[ "$(md5sum < /boot/system/servers/registrar)" = "$(md5sum < ~/hl6/registrar)" ]' && log "C2: fixed registrar still installed"
fi
$VM '(shutdown </dev/null >/dev/null 2>&1 &)'
for i in $(seq 1 45); do [ "$(vmstatus)" = stopped ] && break; sleep 2; done
log "C power off from desktop: VM status $(vmstatus)"
[ "$(vmstatus)" = stopped ] || { shot C-poweroff-fail; $PVE POST /nodes/pve/qemu/$ID/status/stop >/dev/null; sleep 10; }
startvm || { log "no ssh after start; stop"; finish; }

# D. headless + registrar override
$VM 'mkdir -p /boot/system/settings/user_launch /boot/system/settings/launch && printf "service x-vnd.Haiku-app_server {\n\tdisabled\n}\nservice x-vnd.Be-TRAK {\n\tdisabled\n}\nservice x-vnd.Be-TSKB {\n\tdisabled\n}\nservice x-vnd.Be-POST {\n\tdisabled\n}\nservice x-vnd.Haiku-consoled {\n\tlaunch /system/bin/consoled\n}\n" > /boot/system/settings/user_launch/headless && printf "service x-vnd.Haiku-registrar {\n\tlaunch /boot/home/hl6/registrar\n}\n" > /boot/system/settings/launch/registrar-test && sync'
reboot_wait; rc=$?
[ $rc = 0 ] || { log "D: rc $rc after reboot into headless+override (hang?)"; shot D-fail; finish; }
state D-headless
$VM 'ps | grep -q "hl6/[r]egistrar"' && log "D: registrar from ~/hl6 running (override applied)" || log "D: WARNING override registrar NOT running"
$VM 'ps | grep -q "servers/app_[s]erver"' && log "D: WARNING app_server running" || log "D: headless (no app_server)"
$VM 'ps | grep -q "[c]onsoled"' && log "D: consoled running" || log "D: WARNING no consoled"
log "D: registrar job requires: $(grep -i 'requires' $OUT/D-headless.txt | tr -s ' \t' ' ')"
shot D-console
$VM "cd ~/hl6 && sh tests.sh headless $ARCHS" 2>&1 | clean > $OUT/D-tools.txt
cat $OUT/D-tools.txt | tee -a $OUT/ht.log
reboot_wait; rc=$?
[ $rc = 0 ] && log "D: shutdown -r headless: REBOOTED" || { log "D: shutdown -r headless: rc $rc"; shot D-reboot-fail; finish; }
state D-headless-2
$VM 'ps | grep -q "hl6/[r]egistrar"' && log "D: override registrar running after reboot"
$VM '(shutdown </dev/null >/dev/null 2>&1 &)'
for i in $(seq 1 45); do [ "$(vmstatus)" = stopped ] && break; sleep 2; done
log "D: power off headless: VM status $(vmstatus)"
[ "$(vmstatus)" = stopped ] || shot D-poweroff-fail
finish
