#!/bin/bash
# ht5.sh <vmid>: test the BApplication init error fix (needs buildbe.sh first).
# 1. desktop: stock vs fixed libbe (LIBRARY_PATH), no install
# 2. snapshot, user_launch headless override, reboot, same checks headless
# 3. stop, rollback, delete snapshot, remove ~/hlbe
set -u
ID=$1
S=/c/Users/Alan/AppData/Local/Temp/claude/ca7dd5780012f1f0/6fd6e46e-2c50-4c23-87e4-b7a3508b9f30/scratchpad
H=/c/Users/Alan/AppData/Local/Temp/claude/s/488868204755/scratchpad/headless
A=/c/Users/Alan/AppData/Local/Temp/claude/s/488868204755/scratchpad/appinit
VM="timeout 300 sh $H/vm$ID.sh"
PVE="sh $S/pve/pve.sh"
SNAP=appinit-claude
OUT=$A/results-$ID; mkdir -p $OUT
case $ID in 108) ARCHS="x86_64";; 109) ARCHS="x86_gcc2 x86";; esac
[ $# -gt 1 ] && { shift; ARCHS="$*"; }
OUT=$A/results-$ID-$(echo $ARCHS | tr " " _); mkdir -p $OUT
IP=$(grep -o 'user@[0-9.]*' $H/vm$ID.sh | cut -d@ -f2)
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
finish() {
	$PVE POST /nodes/pve/qemu/$ID/status/stop >/dev/null; sleep 10
	r=$($PVE POST /nodes/pve/qemu/$ID/snapshot/$SNAP/rollback); waittask "$r" && log "rolled back"
	r=$($PVE DELETE /nodes/pve/qemu/$ID/snapshot/$SNAP); waittask "$r" && log "snapshot deleted"
	r=$($PVE POST /nodes/pve/qemu/$ID/status/start); waittask "$r"
	sleep 30; waitssh 25 && log "up on stock" || log "NO SSH after rollback"
	$VM 'rm -rf ~/hlbe; ls ~/hlbe 2>&1; ls /boot/system/settings/user_launch 2>&1; uptime' 2>&1 | clean | tee -a $OUT/ht.log
	log "=== done"; exit 0
}

log "=== BApplication init error test VM $ID start"
SSH_ASKPASS=$S/askpass.sh SSH_ASKPASS_REQUIRE=force DISPLAY=:0 timeout 30 ssh -o LogLevel=ERROR user@$IP 'cat > ~/hlbe/tests.sh' < $A/tests.sh
$VM "cd ~/hlbe && ls -l . */libbe.so && sh tests.sh desktop $ARCHS" 2>&1 | clean > $OUT/desktop.txt
cat $OUT/desktop.txt | tee -a $OUT/ht.log

$VM sync
$PVE GET /nodes/pve/qemu/$ID/snapshot | grep -q "\"name\":\"$SNAP\"" && { r=$($PVE DELETE /nodes/pve/qemu/$ID/snapshot/$SNAP); waittask "$r"; }
r=$($PVE POST /nodes/pve/qemu/$ID/snapshot -d snapname=$SNAP -d vmstate=0 -d description=appinit-test)
waittask "$r" || { log "snapshot failed; stop"; exit 1; }
log "snapshot taken"
$VM 'mkdir -p /boot/system/settings/user_launch && printf "service x-vnd.Haiku-app_server {\n\tdisabled\n}\nservice x-vnd.Be-TRAK {\n\tdisabled\n}\nservice x-vnd.Be-TSKB {\n\tdisabled\n}\nservice x-vnd.Be-POST {\n\tdisabled\n}\nservice x-vnd.Haiku-consoled {\n\tlaunch /system/bin/consoled\n}\n" > /boot/system/settings/user_launch/headless && sync && (shutdown -r </dev/null >/dev/null 2>&1 &)' 2>&1 | clean
sleep 60
waitssh 20 || { log "no ssh after headless reboot"; finish; }
sleep 15
$VM "cd ~/hlbe && sh tests.sh headless $ARCHS" 2>&1 | clean > $OUT/headless.txt
cat $OUT/headless.txt | tee -a $OUT/ht.log
finish
