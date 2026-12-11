#!/bin/bash
# VM 108 (stock kernel): mlock_truncate_race_test shared (expect the WiredCount panic) and private (the route PR 1088's
# reviewer named), 3 x 60 s each, inside Proxmox snapshot mlock-private-test; warm reset after a panic, previous_syslog
# kept; rollback and snapshot delete at the end.
S=/c/Users/Alan/AppData/Local/Temp/claude/ca7dd5780012f1f0/6fd6e46e-2c50-4c23-87e4-b7a3508b9f30/scratchpad
D=$S/hf/review-round-2026-12-11; O=$D/mlock-private-stock.txt; PVE=$S/pve/pve.sh; N=108; SNAP=mlock-private-test
export SSH_ASKPASS=$S/askpass.sh SSH_ASKPASS_REQUIRE=force DISPLAY=:0
F='WARNING\|vulnerable\|upgraded\|^\*\*'
r() { timeout ${T:-120} $S/vm.sh "$1" 2>&1 < /dev/null | grep -v "$F"; }
log() { echo "$(date +%T) $*" | tee -a $O; }
alive() { for i in 1 2 3; do timeout 15 $S/vm.sh true > /dev/null 2>&1 < /dev/null && return 0; sleep 10; done; return 1; }
waitboot() { sleep 40; for i in $(seq 1 60); do timeout 15 $S/vm.sh true >/dev/null 2>&1 </dev/null && { sleep 10; return 0; }; sleep 5; done; return 1; }
snapcount() { $PVE GET /nodes/pve/qemu/$N/snapshot | grep -c "\"name\":\"$SNAP\""; }
: > $O
log "start; kernel $(r 'uname -v')"
scp -q $D/mlock_truncate_race_test.c user@192.168.250.133:t15585/ </dev/null
log "build: $(r 'cd ~/t15585 && gcc -Wall -O2 -o mlock_truncate_race_test mlock_truncate_race_test.c 2>&1 | head -5; ls mlock_truncate_race_test && sync')"
[ "$(snapcount)" = 0 ] || { log "snapshot exists; stopping"; exit 1; }
$PVE POST /nodes/pve/qemu/$N/snapshot --data-urlencode "snapname=$SNAP" --data-urlencode "description=PR 1088 private-mapping check (Claude mc-d245a2, 2026-12-11); delete after" --data-urlencode "vmstate=0" >/dev/null
for i in $(seq 1 30); do [ "$(snapcount)" = 1 ] && break; sleep 10; done
[ "$(snapcount)" = 1 ] || { log "snapshot missing; stopping"; exit 1; }; sleep 15; log "snapshot taken"
for mode in shared private; do for i in 1 2 3; do
	start=$(date +%s)
	out=$(T=150 r "cd /boot/home/t15585 && timeout -k 5 75 ./mlock_truncate_race_test 60 $mode; echo rc=\$?")
	sleep 15
	if echo "$out" | grep -q rc= && alive; then log "$mode #$i: $(echo $out)"; continue; fi
	if alive; then log "$mode #$i: no answer, machine up: $(echo $out)"; continue; fi
	log "$mode #$i: MACHINE DOWN after $(( $(date +%s) - start )) s; warm reset"
	$PVE POST /nodes/pve/qemu/$N/status/reset >/dev/null
	waitboot || { log "no boot after reset"; break 2; }
	P=$D/mlock-private-stock-prev-$mode-$i.txt
	scp -q user@192.168.250.133:/var/log/previous_syslog $P </dev/null
	log "  $(grep -a -m1 'PANIC\|ASSERT' $P | cut -c1-200)"
	log "  $(grep -a -A40 'PANIC' $P | grep -a '<kernel' | sed 's/.*<kernel_x86_64> //' | grep -v 'debug\|panic\|intr_bottom' | head -4 | tr '\n' '<')"
done; done
log "rolling back"; $PVE POST /nodes/pve/qemu/$N/status/stop >/dev/null; sleep 20
$PVE POST /nodes/pve/qemu/$N/snapshot/$SNAP/rollback >/dev/null; sleep 40
$PVE POST /nodes/pve/qemu/$N/status/start >/dev/null
if waitboot; then $PVE DELETE /nodes/pve/qemu/$N/snapshot/$SNAP >/dev/null; sleep 20; log "rolled back; snapshot left: $(snapcount); snapshots: $($PVE GET /nodes/pve/qemu/$N/snapshot | grep -o '"name":"[^"]*"' | tr '\n' ' ')"
else log "VM did not boot after rollback; snapshot kept"; fi
log "done"
