#!/bin/bash
# tcp shutdown wakes reader (VM 109 x86_gcc2): build the tcp module with the fix from the clone, then in snapshot tcp-shutdown-test run tcp_shutdown_select_test (gcc2+x86) and selectwake, stock and fixed; rollback, delete snapshot.
S=/c/Users/Alan/AppData/Local/Temp/claude/ca7dd5780012f1f0/6fd6e46e-2c50-4c23-87e4-b7a3508b9f30/scratchpad
D=$S/hf/review-round-2026-12-11; O=$D/tcpsd-systest3.txt; PVE=$S/pve/pve.sh; N=109; SNAP=tcp-shutdown-test; H=192.168.250.136
export SSH_ASKPASS=$S/askpass.sh SSH_ASKPASS_REQUIRE=force DISPLAY=:0
r() { timeout ${T:-300} $S/vm109.sh "$1" 2>&1 < /dev/null | grep -v 'WARN\|vulner\|upgraded'; }
log() { echo "$(date +%T) $*" >> $O; }
waitboot() { sleep 40; for k in $(seq 1 60); do timeout 15 $S/vm109.sh true >/dev/null 2>&1 </dev/null && { sleep 15; return 0; }; sleep 5; done; return 1; }
snapcount() { $PVE GET /nodes/pve/qemu/$N/snapshot | grep -c "\"name\":\"$SNAP\""; }
: > $O; log "start"
scp -q $D/tcpsd-build.sh $D/tcpsd.diff $D/tcpsd-prep.sh $S/hf/libnetapi-audit/build32/fixed/src/kits/network/libnetapi/SocketMessenger.cpp $S/hf/libnetapi-audit/stress/sockmsgdiag.cpp $S/wttsd/src/tests/system/network/tcp_connection_test.cpp $S/wttsd/src/tests/system/network/tcp_reset_send_test.cpp user@$H:abt/ </dev/null
for v in fixed; do
	log "build $v: $(T=900 r "bash ~/abt/tcpsd-build.sh $v" | tr '\n' ' ')"
done
r 'test -f ~/abt/tcp-fixed && echo both' | grep -q "^both" || { log "modules missing; stopping"; exit 1; }
log "prep: $(T=1500 r "bash ~/abt/tcpsd-prep.sh" | tr "\n" " ")"
run() { for c in gcc2 x86; do echo "== $1, $c" >> $O; r "cd ~/abt && echo \"tcp module: \$(listimage 1 | grep -o '/[^ ]*protocols/tcp' | head -1)\"; for t in tcp_connection_test tcp_reset_send_test; do timeout -s KILL 120 ./\$t-$c > \$t.out 2>&1; echo \"\$t exit \$?: \$(tail -1 \$t.out)\"; done; LIBRARY_PATH=/boot/home/nltest32/lib-$c-fixed:/boot/home/config/non-packaged/lib:/boot/system/non-packaged/lib:/boot/system/lib timeout -s KILL 900 ./smd-$c 1048576 ${ROUNDS:-100} | tail -12; echo \"(smd exit \$?)\"" >> $O; done; }
r sync >/dev/null
[ "$(snapcount)" = 0 ] || { log "snapshot exists; stopping"; exit 1; }
$PVE POST /nodes/pve/qemu/$N/snapshot --data-urlencode "snapname=$SNAP" --data-urlencode "description=tcp shutdown wake module test (Claude mc-d245a2, 2026-12-11); delete after" --data-urlencode "vmstate=0" >/dev/null
for k in $(seq 1 30); do [ "$(snapcount)" = 1 ] && break; sleep 10; done
[ "$(snapcount)" = 1 ] || { log "snapshot missing; stopping"; exit 1; }; sleep 15; log "snapshot taken"
ROUNDS=3 run stock
for v in fixed; do
	r "mkdir -p /boot/system/non-packaged/add-ons/kernel/network/protocols && cp ~/abt/tcp-$v /boot/system/non-packaged/add-ons/kernel/network/protocols/tcp && sync && echo installed $v" >> $O
	r '(sleep 1; shutdown -r) >/dev/null 2>&1 &' >/dev/null; waitboot || { log "no boot with $v"; break; }
	ROUNDS=200 run "$v module"
done
log "rolling back"; $PVE POST /nodes/pve/qemu/$N/status/stop >/dev/null; sleep 20
$PVE POST /nodes/pve/qemu/$N/snapshot/$SNAP/rollback >/dev/null; sleep 40
$PVE POST /nodes/pve/qemu/$N/status/start >/dev/null
if waitboot; then log "after rollback: $(r 'ls /boot/system/non-packaged/add-ons/kernel/network/protocols/tcp 2>&1 | head -1')"; $PVE DELETE /nodes/pve/qemu/$N/snapshot/$SNAP >/dev/null; sleep 20; log "snapshot left: $(snapcount); snapshots: $($PVE GET /nodes/pve/qemu/$N/snapshot | grep -o '"name":"[^"]*"' | tr '\n' ' ')"
else log "VM did not boot after rollback; snapshot kept"; fi
log "done"
