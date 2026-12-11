#!/bin/bash
# PR 1039 on VM 109 (x86_gcc2): build the udp module from the PR's first version (v1) and the fixed one (v2) in the VM's
# source clone (restored after), then inside Proxmox snapshot udp-1039-test: udp_bind_connected_test (gcc2 + x86 builds)
# (diffs applied on the clone's HEAD a44e58706a: checking out base 0f06921162 rebuilt host tools and failed in mime_db)
# with the stock module, v1 and v2 installed in non-packaged (reboot each); rollback and delete the snapshot.
S=/c/Users/Alan/AppData/Local/Temp/claude/ca7dd5780012f1f0/6fd6e46e-2c50-4c23-87e4-b7a3508b9f30/scratchpad
D=$S/hf/review-round-2026-12-11; O=$D/udp1039-systest.txt; PVE=$S/pve/pve.sh; N=109; SNAP=udp-1039-test; H=192.168.250.136
export SSH_ASKPASS=$S/askpass.sh SSH_ASKPASS_REQUIRE=force DISPLAY=:0
r() { timeout ${T:-300} $S/vm109.sh "$1" 2>&1 < /dev/null | grep -v 'WARN\|vulner\|upgraded'; }
log() { echo "$(date +%T) $*" >> $O; }
waitboot() { sleep 40; for k in $(seq 1 60); do timeout 15 $S/vm109.sh true >/dev/null 2>&1 </dev/null && { sleep 15; return 0; }; sleep 5; done; return 1; }
snapcount() { $PVE GET /nodes/pve/qemu/$N/snapshot | grep -c "\"name\":\"$SNAP\""; }
: > $O; log "start"
while ! grep -q "^done$" $S/hf/libnetapi-audit/build32/sockmsg-x86-rerun.txt 2>/dev/null; do sleep 20; done
scp -q $D/1039-v1.diff $D/1039-v2.diff $D/udp_bind_connected_test.cpp user@$H:abt/ </dev/null
for v in v1 v2; do
	log "build $v: $(T=3000 r "cd /boot/home/Desktop/sources/haiku || exit 1; ORIG=\$(git rev-parse HEAD); git apply ~/abt/1039-$v.diff || exit 1; (cd generated; jam -q udp > ~/abt/udp-$v-jam.log 2>&1; echo jam \$?); f=\$(find generated/objects -path '*protocols/udp/udp' -type f -newer ~/abt/1039-$v.diff | head -1); echo \$f; [ -n \"\$f\" ] && cp \$f ~/abt/udp-$v && md5sum ~/abt/udp-$v | cut -c1-8; git checkout -q -- . && git checkout -q --detach \$ORIG; echo restored \$(git status --short --untracked-files=no | wc -l) \$(git rev-parse --short=10 HEAD)" | tr '\n' ' ')"
done
r 'test -f ~/abt/udp-v1 && test -f ~/abt/udp-v2 && echo both' | grep -q "^both" || { log "modules missing; stopping"; exit 1; }
log "test build: $(r 'cd ~/abt && g++ -Wall -Wno-multichar -o ubc-gcc2 udp_bind_connected_test.cpp -lnetwork 2>&1 | head -3; setarch x86 g++ -Wall -Wextra -o ubc-x86 udp_bind_connected_test.cpp -lnetwork 2>&1 | head -3; ls ubc-gcc2 ubc-x86 | tr "\n" " "')"
run() { for c in gcc2 x86; do echo "== $1, test built with $c" >> $O; r "cd ~/abt && echo \"udp module: \$(listimage 1 | grep -o '/[^ ]*protocols/udp' | head -1)\"; timeout -s KILL 60 ./ubc-$c; echo \"(exit \$?)\"" >> $O; done; }
r sync >/dev/null
[ "$(snapcount)" = 0 ] || { log "snapshot exists; stopping"; exit 1; }
$PVE POST /nodes/pve/qemu/$N/snapshot --data-urlencode "snapname=$SNAP" --data-urlencode "description=PR 1039 udp module test (Claude mc-d245a2, 2026-12-11); delete after" --data-urlencode "vmstate=0" >/dev/null
for k in $(seq 1 30); do [ "$(snapcount)" = 1 ] && break; sleep 10; done
[ "$(snapcount)" = 1 ] || { log "snapshot missing; stopping"; exit 1; }; sleep 15; log "snapshot taken"
run stock
for v in v1 v2; do
	r "mkdir -p /boot/system/non-packaged/add-ons/kernel/network/protocols && cp ~/abt/udp-$v /boot/system/non-packaged/add-ons/kernel/network/protocols/udp && sync && echo installed $v" >> $O
	r '(sleep 1; shutdown -r) >/dev/null 2>&1 &' >/dev/null; waitboot || { log "no boot with $v"; break; }
	run "$v module"
done
log "rolling back"; $PVE POST /nodes/pve/qemu/$N/status/stop >/dev/null; sleep 20
$PVE POST /nodes/pve/qemu/$N/snapshot/$SNAP/rollback >/dev/null; sleep 40
$PVE POST /nodes/pve/qemu/$N/status/start >/dev/null
if waitboot; then log "after rollback: $(r 'ls /boot/system/non-packaged/add-ons/kernel/network/protocols/udp 2>&1 | head -1')"; $PVE DELETE /nodes/pve/qemu/$N/snapshot/$SNAP >/dev/null; sleep 20; log "snapshot left: $(snapcount); snapshots: $($PVE GET /nodes/pve/qemu/$N/snapshot | grep -o '"name":"[^"]*"' | tr '\n' ' ')"
else log "VM did not boot after rollback; snapshot kept"; fi
log "done"
