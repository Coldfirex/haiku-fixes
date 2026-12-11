#!/bin/bash
# tcp shutdown wakes reader, x86_64 (VM 108): inside snapshot tcp-shutdown-test run tcp_shutdown_select_test and
# the BSocketMessenger loop (fixed libbnetapi in ~/nltest/build/fixed/lib) with the stock tcp module, then with
# ~/tcp64/tcp (tcp64-build.sh) in non-packaged; rollback and delete the snapshot.
S=/c/Users/Alan/AppData/Local/Temp/claude/ca7dd5780012f1f0/6fd6e46e-2c50-4c23-87e4-b7a3508b9f30/scratchpad
D=$S/hf/review-round-2026-12-11; O=$D/tcp64-systest.txt; PVE=$S/pve/pve.sh; N=108; SNAP=tcp-shutdown-test
export SSH_ASKPASS=$S/askpass.sh SSH_ASKPASS_REQUIRE=force DISPLAY=:0
r() { timeout ${T:-300} $S/vm.sh "$1" 2>&1 < /dev/null | grep -v 'WARN\|vulner\|upgraded'; }
log() { echo "$(date +%T) $*" >> $O; }
waitboot() { sleep 40; for k in $(seq 1 60); do timeout 15 $S/vm.sh true >/dev/null 2>&1 </dev/null && { sleep 15; return 0; }; sleep 5; done; return 1; }
snapcount() { $PVE GET /nodes/pve/qemu/$N/snapshot | grep -c "\"name\":\"$SNAP\""; }
: > $O; log "start"
LIB=/boot/home/nltest/build/fixed/lib:/boot/home/config/non-packaged/lib:/boot/system/non-packaged/lib:/boot/system/lib
run() { echo "== $1" >> $O; r "cd ~/nltest && echo \"tcp module: \$(listimage 1 | grep -o '/[^ ]*protocols/tcp' | head -1)\"; timeout -s KILL 120 ./tsst | grep -v '^ok'; LIBRARY_PATH=$LIB timeout -s KILL 900 ./sockmsgdiag 1048576 $2 | tail -12; echo \"(smd exit \$?)\"" >> $O; }
r 'test -f ~/tcp64/tcp && nm -D ~/nltest/build/fixed/lib/libbnetapi.so | grep -qw shutdown && echo ready' | grep -q ready || { log "module or library missing; stopping"; exit 1; }
r sync >/dev/null
[ "$(snapcount)" = 0 ] || { log "snapshot exists; stopping"; exit 1; }
$PVE POST /nodes/pve/qemu/$N/snapshot --data-urlencode "snapname=$SNAP" --data-urlencode "description=tcp shutdown wake module test (Claude mc-d245a2, 2026-12-11); delete after" --data-urlencode "vmstate=0" >/dev/null
for k in $(seq 1 30); do [ "$(snapcount)" = 1 ] && break; sleep 10; done
[ "$(snapcount)" = 1 ] || { log "snapshot missing; stopping"; exit 1; }; sleep 15; log "snapshot taken"
T=1000 run stock 20
r "mkdir -p /boot/system/non-packaged/add-ons/kernel/network/protocols && cp ~/tcp64/tcp /boot/system/non-packaged/add-ons/kernel/network/protocols/tcp && sync && echo installed fixed" >> $O
r '(sleep 1; shutdown -r) >/dev/null 2>&1 &' >/dev/null
if waitboot; then T=1000 run "fixed module" 300; else log "no boot with fixed module"; fi
log "rolling back"; $PVE POST /nodes/pve/qemu/$N/status/stop >/dev/null; sleep 20
$PVE POST /nodes/pve/qemu/$N/snapshot/$SNAP/rollback >/dev/null; sleep 40
$PVE POST /nodes/pve/qemu/$N/status/start >/dev/null
if waitboot; then log "after rollback: $(r 'ls /boot/system/non-packaged/add-ons/kernel/network/protocols/tcp 2>&1 | head -1')"; $PVE DELETE /nodes/pve/qemu/$N/snapshot/$SNAP >/dev/null; sleep 20; log "snapshot left: $(snapcount); snapshots: $($PVE GET /nodes/pve/qemu/$N/snapshot | grep -o '"name":"[^"]*"' | tr '\n' ' ')"
else log "VM did not boot after rollback; snapshot kept"; fi
log "done"
