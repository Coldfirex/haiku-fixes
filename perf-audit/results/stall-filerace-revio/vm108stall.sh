#!/bin/bash
# t15585 lead from nvmm-audit: stress-ng filerace/revio stall stock BFS. VM 108 under snapshot stall-claude:
# fresh boot, run the stressor, probe; if stalled enter KDL via Proxmox sendkey, type diagnostics, reset, read previous_syslog.
S=/c/Users/Alan/AppData/Local/Temp/claude/ca7dd5780012f1f0/6fd6e46e-2c50-4c23-87e4-b7a3508b9f30/scratchpad
P=/c/Users/Alan/AppData/Local/Temp/claude/s/113777346972/scratchpad
PV="sh $S/pve/pve.sh"; Q=/nodes/pve/qemu/108; IP=192.168.250.133
export SSH_ASKPASS=$P/askpass.sh SSH_ASKPASS_REQUIRE=force DISPLAY=:0
V="timeout 600 ssh -o LogLevel=ERROR -o ConnectTimeout=10 -o ServerAliveInterval=15 user@$IP"
C=$S/t15585/COORDINATION.md
up() { [ "$(timeout 25 ssh -o LogLevel=ERROR -o ConnectTimeout=10 user@$IP 'echo up' 2>/dev/null)" = up ]; }
waitup() { sleep ${1:-45}; for i in $(seq 1 ${2:-30}); do up && return 0; sleep 10; done; return 1; }
pingok() { ping -n 1 -w 2000 $IP 2>/dev/null | grep -q TTL= && echo ping-ok || echo ping-FAIL; }
vmcpu() { $PV GET $Q/status/current 2>/dev/null | grep -o '"cpu":[0-9.e-]*' | cut -d: -f2; }
snapwait() { for i in $(seq 1 60); do if $PV GET $Q/snapshot 2>/dev/null | grep -q "\"name\":\"$1\""; then [ "$2" = present ] && return 0; else [ "$2" = absent ] && return 0; fi; sleep 5; done; return 1; }
key() { $PV PUT $Q/sendkey -d key=$1 > /dev/null 2>&1 || $PV POST $Q/sendkey -d key=$1 > /dev/null 2>&1; }
type_line() { local s="$1" i c; for ((i=0; i<${#s}; i++)); do c=${s:i:1}
	case "$c" in " ") key spc;; "_") key shift-minus;; *) key "$c";; esac; done; key ret; sleep 4; }
kdl_capture() {	# <tag>
	key alt-sysrq-d; sleep 5
	echo "[$1] in KDL? $(pingok)"
	type_line "running"; type_line "bt"; type_line "cpu 1"; type_line "bt"; type_line "cpu 0"
	type_line "waiting"; type_line "ready"; type_line "mounts"
	sleep 5
}
L=$(grep -n "VM 108" $C | grep -v "^[0-9]*:- [0-9-]* [0-9:]* perf-scaling" | tail -1 | cut -d: -f1)
sed -n "${L}p" $C | grep -q RELEASED || { echo "VM 108 booked by someone"; sed -n "${L}p" $C; exit 1; }
busy=$($V 'ps | grep -iE "stress|jam|gcc|fuzz|profile|archtest|checkfs" | grep -v grep | wc -l')
[ "$busy" = "0" ] || { echo "VM 108 busy ($busy)"; exit 1; }
echo "- $(date +%Y-%m-%d) $(date +%H:%M) perf-scaling (4b00da): VM 108 BOOKED ~90 min (t15585 stall lead from nvmm-audit): Proxmox snapshot stall-claude; stress-ng filerace / revio on /boot/home until it stalls, KDL via Proxmox sendkey, hard resets; ROLLBACK + snapshot delete at the end." >> $C
$PV POST $Q/snapshot -d snapname=stall-claude -d description=perf-scaling-t15585-stall > /dev/null; snapwait stall-claude present || { echo "snapshot failed"; exit 1; }; echo snapshot-ok
run_one() {	# <stressor>
	local st=$1
	echo "======== $st: fresh boot"
	$V 'shutdown -r' > /dev/null 2>&1; waitup 45 30 || { echo "no boot"; return 1; }
	$V 'uname -v; df -h /boot | tail -1; mkdir -p ~/soak; rm -rf ~/soak/*; ps | wc -l'
	if [ "$st" = filerace ]; then
		echo "--- KDL key check on a healthy VM"
		key alt-sysrq-d; sleep 6; echo "after key: $(pingok)"; type_line "continue"; sleep 5; echo "after continue: $(pingok)"; up && echo ssh-ok || echo "ssh not back"
	fi
	$V "cd ~ && nohup stress-ng --$st 2 --timeout 30s --verify --temp-path ~/soak > ~/stall-$st.log 2>&1 < /dev/null & echo started" 
	local t0=$(date +%s) fails=0 stalled=0
	for i in $(seq 1 30); do sleep 10
		if up; then fails=0; s=ssh-ok; else fails=$((fails+1)); s=ssh-FAIL; fi
		echo "t+$(( $(date +%s)-t0 ))s $s $(pingok) vmcpu=$(vmcpu)"
		if [ $fails -ge 4 ]; then stalled=1; break; fi
		[ $(( $(date +%s)-t0 )) -gt 120 ] && [ $fails = 0 ] && $V "ps | grep -c '[s]tress-ng'" | grep -qx 0 && break
	done
	if [ $stalled = 0 ]; then echo "$st: NO STALL"; $V "tail -8 ~/stall-$st.log"; return 0; fi
	echo "$st: STALLED; watching 2 more min"
	for i in 1 2 3 4; do sleep 30; echo "t+$(( $(date +%s)-t0 ))s $(up && echo ssh-ok || echo ssh-FAIL) $(pingok) vmcpu=$(vmcpu)"; done
	kdl_capture $st
	$PV POST $Q/status/reset > /dev/null; echo reset-sent
	waitup 60 30 || { echo "not up after reset"; return 1; }
	$V 'cat /var/log/previous_syslog' > $P/vm108stall-$st-previous_syslog.txt 2>/dev/null
	echo "previous_syslog: $(wc -l < $P/vm108stall-$st-previous_syslog.txt) lines"
	grep -n "Welcome to Kernel\|^PANIC\|KDL" $P/vm108stall-$st-previous_syslog.txt | tail -5
}
run_one filerace
run_one revio
echo "======== cleanup: rollback"
$PV POST $Q/snapshot/stall-claude/rollback > /dev/null; sleep 20
for i in $(seq 1 30); do st=$($PV GET $Q/status/current 2>/dev/null | grep -o '"status":"[^"]*"' | cut -d'"' -f4); [ "$st" = running ] && break; [ "$st" = stopped ] && { $PV POST $Q/status/start > /dev/null; sleep 10; }; sleep 5; done; echo "vm status $st"
waitup 30 30 && $V "ls ~/soak 2>&1 | head -1; uptime" || echo "VM 108 NOT UP after rollback"
$PV DELETE $Q/snapshot/stall-claude > /dev/null; snapwait stall-claude absent && echo snapshot-deleted
up && echo "- $(date +%Y-%m-%d) $(date +%H:%M) perf-scaling (4b00da): VM 108 RELEASED (rolled back to stock, snapshot stall-claude deleted, nothing of mine running)." >> $C || echo "VM 108 not released (unreachable)"
echo ALL-DONE
