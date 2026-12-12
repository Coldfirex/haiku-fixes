#!/bin/bash
# ipv4mcif108.sh: VM 108. Inside Proxmox snapshot ipv4-mcif-test, for M F M F (M = main f3139561f5 network modules,
# F = M + the IPv4 IP_MULTICAST_IF getsockopt fix): put ~/al/v6/<v> in ~/config/non-packaged/add-ons/kernel/network,
# reboot, check the modules came from there, run mcif_race (1 setter, 3 readers) 2 x 30 s. Rollback + delete after.
D=/c/Users/Alan/AppData/Local/Temp/claude/s/686268761463/scratchpad/ipv6mc
PVE=/c/Users/Alan/AppData/Local/Temp/claude/ca7dd5780012f1f0/6fd6e46e-2c50-4c23-87e4-b7a3508b9f30/scratchpad/pve/pve.sh
V=/c/Users/Alan/AppData/Local/Temp/claude/s/686268761463/scratchpad/vm8.sh
O=$D/ipv4mcif108.txt; N=108; SNAP=ipv4-mcif-test; NP=/boot/home/config/non-packaged/add-ons/kernel/network
F='WARNING\|vulnerable\|upgraded\|pq.html\|^\*\*\|post-quantum\|store now'
r() { timeout ${T:-120} sh $V "$1" 2>&1 < /dev/null | grep -v -i "$F"; }
log() { echo "$(date +%T) $*" | tee -a $O; }
waitboot() { sleep 40; for i in $(seq 1 60); do timeout 15 sh $V true >/dev/null 2>&1 </dev/null && { sleep 10; return 0; }; sleep 5; done; return 1; }
snapcount() { sh $PVE GET /nodes/pve/qemu/$N/snapshot | grep -c "\"name\":\"$SNAP\""; }
reset() { sh $PVE POST /nodes/pve/qemu/$N/status/reset >/dev/null; waitboot; }
eval "$(grep "^export" $V)"; export SSH_ASKPASS_REQUIRE=force DISPLAY=:0
: > $O
log "start; kernel $(r 'uname -v')"
pre=$(r 'ls ~/al/v6/M/protocols/ipv4 ~/al/v6/F/protocols/ipv4 ~/al/v6/M/stack ~/al/mcif_race >/dev/null && echo READY; [ -n "$(find ~/config/non-packaged/add-ons/kernel/network -type f 2>/dev/null)" ] && echo NPFILES')
log "pre: $(echo $pre)"; [ "$pre" = READY ] || { log "not ready; stopping before any change"; exit 1; }
[ "$(snapcount)" = 0 ] || { log "snapshot exists; stopping"; exit 1; }
sh $PVE POST /nodes/pve/qemu/$N/snapshot --data-urlencode "snapname=$SNAP" --data-urlencode "description=IPv4 IP_MULTICAST_IF race test (Claude audits-left a1f533, 2026-12-12); delete after" --data-urlencode "vmstate=0" >/dev/null
for i in $(seq 1 30); do [ "$(snapcount)" = 1 ] && break; sleep 10; done
[ "$(snapcount)" = 1 ] || { log "snapshot missing; stopping"; exit 1; }; sleep 15; log "snapshot taken"
n=0
for v in ${VARIANTS:-M F M F}; do
	n=$((n + 1)); tag=$n-$v
	r "rm -rf $NP; mkdir -p $(dirname $NP); cp -r ~/al/v6/$v $NP && sync && echo copied" > /dev/null
	r 'shutdown -r' > /dev/null 2>&1; waitboot || { log "$tag: no boot; reset"; reset || { log "$tag: still down"; break; }; }
	log "$tag: modules from non-packaged: $(r "listimage 1 | grep -c 'non-packaged/add-ons/kernel/network'; md5sum $NP/protocols/ipv4 | cut -c1-8" | tr '\n' ' ')"
	for k in 1 2; do
		out=$(T=120 r 'cd ~/al && ./mcif_race 192.168.250.133 30 3; echo rc=$?')
		log "$tag race $k: $(echo $out)"
		echo "$out" | grep -q rc= || { log "$tag: no answer; reset"; reset; break; }
	done
	log "$tag syslog KDL/PANIC/ASSERT: $(r 'grep -a -c "KDL\|PANIC\|ASSERT" /var/log/syslog')"
done
log "rolling back"; sh $PVE POST /nodes/pve/qemu/$N/status/stop >/dev/null; sleep 20
sh $PVE POST /nodes/pve/qemu/$N/snapshot/$SNAP/rollback >/dev/null; sleep 40
sh $PVE POST /nodes/pve/qemu/$N/status/start >/dev/null
if waitboot; then sh $PVE DELETE /nodes/pve/qemu/$N/snapshot/$SNAP >/dev/null; sleep 20; log "rolled back; kernel $(r 'uname -v'); non-packaged network files: $(r "find $NP -type f | wc -l") (0 = clean); snapshot left: $(snapcount)"
else log "VM did not boot after rollback; snapshot kept"; fi
log "done"
