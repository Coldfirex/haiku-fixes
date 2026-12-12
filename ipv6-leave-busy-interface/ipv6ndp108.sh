#!/bin/bash
# ipv6ndp108.sh: VM 108. Inside snapshot ipv6-ndp-test, for N L N L N L (N = main f3139561f5 + #1183 + NDP leave fix,
# L = N + IPv6 lock-order fix): ctl.sh C2 (inet6 address, delete, re-add, no multicast), then put ~/al/v6/<v> in ~/config/non-packaged/add-ons/kernel/network, reboot, check the
# modules came from there, IPv6 multicast flood from this PC (2000 pps, 50 s) while mcstep6 runs mcloop6 and deletes
# and re-adds the interface 3 times. Warm reset if the VM stops answering. Rollback + snapshot delete at the end.
D=/c/Users/Alan/AppData/Local/Temp/claude/s/686268761463/scratchpad/ipv6mc
PVE=/c/Users/Alan/AppData/Local/Temp/claude/ca7dd5780012f1f0/6fd6e46e-2c50-4c23-87e4-b7a3508b9f30/scratchpad/pve/pve.sh
V=/c/Users/Alan/AppData/Local/Temp/claude/s/686268761463/scratchpad/vm8.sh
O=$D/ipv6ndp108.txt; N=108; SNAP=ipv6-ndp-test; NP=/boot/home/config/non-packaged/add-ons/kernel/network
F='WARNING\|vulnerable\|upgraded\|pq.html\|^\*\*\|post-quantum\|store now'
r() { timeout ${T:-120} sh $V "$1" 2>&1 < /dev/null | grep -v -i "$F"; }
log() { echo "$(date +%T) $*" | tee -a $O; }
waitboot() { sleep 40; for i in $(seq 1 60); do timeout 15 sh $V true >/dev/null 2>&1 </dev/null && { sleep 10; return 0; }; sleep 5; done; return 1; }
snapcount() { sh $PVE GET /nodes/pve/qemu/$N/snapshot | grep -c "\"name\":\"$SNAP\""; }
reset() { sh $PVE POST /nodes/pve/qemu/$N/status/reset >/dev/null; waitboot; }
eval "$(grep "^export" $V)"; export SSH_ASKPASS_REQUIRE=force DISPLAY=:0
: > $O
log "start; kernel $(r 'uname -v')"
timeout 60 scp -q -o StrictHostKeyChecking=no $D/mcstep6.sh $D/ctl.sh user@192.168.250.133:al/ </dev/null || { log "scp failed"; exit 1; }
pre=$(r 'ls ~/al/v6/N/protocols/ipv6 ~/al/v6/L/protocols/ipv6 ~/al/v6/N/stack ~/al/mcloop6 >/dev/null && echo READY; [ -n "$(find ~/config/non-packaged/add-ons/kernel/network -type f 2>/dev/null)" ] && echo NPFILES')
log "pre: $(echo $pre)"; [ "$pre" = READY ] || { log "not ready; stopping before any change"; exit 1; }

[ "$(snapcount)" = 0 ] || { log "snapshot exists; stopping"; exit 1; }
sh $PVE POST /nodes/pve/qemu/$N/snapshot --data-urlencode "snapname=$SNAP" --data-urlencode "description=IPv6 NDP leave fix test (Claude audits-left a1f533, 2026-12-12); delete after" --data-urlencode "vmstate=0" >/dev/null
for i in $(seq 1 30); do [ "$(snapcount)" = 1 ] && break; sleep 10; done
[ "$(snapcount)" = 1 ] || { log "snapshot missing; stopping"; exit 1; }; sleep 15; log "snapshot taken"

n=0
for v in ${VARIANTS:-N L N L N L}; do
	n=$((n + 1)); tag=$n-$v
	r "rm -rf $NP; mkdir -p $(dirname $NP); cp -r ~/al/v6/$v $NP && sync && echo copied" > /dev/null
	r 'shutdown -r' > /dev/null 2>&1; waitboot || { log "$tag: no boot; reset"; reset || { log "$tag: still down"; break; }; }
	loaded=$(r "listimage 1 | grep -c 'non-packaged/add-ons/kernel/network'; ls -la $NP/protocols/ipv6 | md5sum | cut -c1-6")
	log "$tag: modules from non-packaged: $(echo $loaded)"
	r "nohup sh ~/al/ctl.sh C2-$tag 1 >/dev/null 2>&1 &" > /dev/null; sleep 50
	c2=$(r "grep -v 'General system' ~/al/v6/ctl-C2-$tag.log | grep 're-add\|teardowns' | tr '\n' ' '")
	log "$tag C2 (inet6 address, delete, re-add): ${c2:-NO ANSWER}"
	[ -n "$c2" ] || { log "$tag: network lost after C2; reset, no flood round"; reset; continue; }
	powershell.exe -NoProfile -ExecutionPolicy Bypass -File "$(cygpath -w $D/pcflood6.ps1)" -Seconds 50 -Pps 2000 > $D/flood-$tag.txt 2>&1 & fl=$!
	sleep 2
	r "nohup sh ~/al/mcstep6.sh $tag 3 > /dev/null 2>&1 &" > /dev/null
	wait $fl
	got=0; for i in $(seq 1 12); do r "grep -q '=== done' ~/al/v6/step-$tag.log && echo DONE" | grep -q DONE && { got=1; break; }; sleep 10; done
	if [ $got = 1 ]; then
		log "$tag (flood $(tr -d '\r' < $D/flood-$tag.txt)): $(r "grep -E 'ipv6:|re-add|network|teardowns|mcloop6:' ~/al/v6/step-$tag.log" | tr '\n' ' ')"
		timeout 60 scp -q -o StrictHostKeyChecking=no user@192.168.250.133:al/v6/step-$tag.log user@192.168.250.133:al/v6/syslog-step-$tag.txt $D/ </dev/null
	else
		log "$tag: NO RESULT (flood $(tr -d '\r' < $D/flood-$tag.txt)); warm reset"
		reset && { timeout 60 scp -q -o StrictHostKeyChecking=no user@192.168.250.133:/var/log/previous_syslog $D/prev-$tag.txt </dev/null; timeout 60 scp -q -o StrictHostKeyChecking=no user@192.168.250.133:al/v6/step-$tag.log $D/ </dev/null; log "  last step: $(tail -1 $D/step-$tag.log 2>/dev/null); $(grep -a -m1 'PANIC\|ASSERT' $D/prev-$tag.txt | cut -c1-200)"; }
	fi
done

log "rolling back"; sh $PVE POST /nodes/pve/qemu/$N/status/stop >/dev/null; sleep 20
sh $PVE POST /nodes/pve/qemu/$N/snapshot/$SNAP/rollback >/dev/null; sleep 40
sh $PVE POST /nodes/pve/qemu/$N/status/start >/dev/null
if waitboot; then sh $PVE DELETE /nodes/pve/qemu/$N/snapshot/$SNAP >/dev/null; sleep 20; log "rolled back; kernel $(r 'uname -v'); non-packaged network files: $(r "find $NP -type f | wc -l") (0 = clean); snapshot left: $(snapcount)"
else log "VM did not boot after rollback; snapshot kept"; fi
log "done"
