#!/bin/bash
# PR 1 test: pwtest.sh <108|109>. Under snapshot pw-claude: base then pw1 kernel (test packages), revio/mix hang tests + write throughput.
VMID=$1
S=/c/Users/Alan/AppData/Local/Temp/claude/ca7dd5780012f1f0/6fd6e46e-2c50-4c23-87e4-b7a3508b9f30/scratchpad
P=/c/Users/Alan/AppData/Local/Temp/claude/s/113777346972/scratchpad
PV="sh $S/pve/pve.sh"; Q=/nodes/pve/qemu/$VMID
if [ $VMID = 108 ]; then IP=192.168.250.133; KF=kernel_x86_64; SN=""; PKDIR='~/pw'; else IP=192.168.250.136; KF=kernel_x86; SN="setarch x86"; PKDIR='~/perf32'; fi
export SSH_ASKPASS=$P/askpass.sh SSH_ASKPASS_REQUIRE=force DISPLAY=:0
V="timeout 1800 ssh -o LogLevel=ERROR -o ConnectTimeout=10 -o ServerAliveInterval=15 user@$IP"
C=$S/t15585/COORDINATION.md
up() { [ "$(timeout 25 ssh -o LogLevel=ERROR -o ConnectTimeout=10 user@$IP 'echo up' 2>/dev/null)" = up ]; }
waitup() { sleep ${1:-45}; for i in $(seq 1 ${2:-40}); do up && return 0; sleep 10; done; return 1; }
vmcpu() { $PV GET $Q/status/current 2>/dev/null | grep -o '"cpu":[0-9.e-]*' | cut -d: -f2; }
snapwait() { for i in $(seq 1 60); do if $PV GET $Q/snapshot 2>/dev/null | grep -q "\"name\":\"$1\""; then [ "$2" = present ] && return 0; else [ "$2" = absent ] && return 0; fi; sleep 5; done; return 1; }
key() { $PV PUT $Q/sendkey -d key=$1 > /dev/null 2>&1; }
type_line() { local s="$1" w=${2:-6} i c; for ((i=0; i<${#s}; i++)); do c=${s:i:1}
	case "$c" in " ") key spc;; "_") key shift-minus;; *) key "$c";; esac; done; key ret; sleep $w; }
L=$(grep -n "VM $VMID" $C | grep -v "^[0-9]*:- [0-9-]* [0-9:]* perf-scaling" | tail -1 | cut -d: -f1)
[ -z "$L" ] || sed -n "${L}p" $C | grep -q RELEASED || { echo "VM $VMID booked by someone"; exit 1; }
busy=$($V 'ps | grep -iE "stress|jam|gcc|fuzz|profile|checkfs" | grep -v grep | wc -l')
[ "$busy" = "0" ] || { echo "VM $VMID busy ($busy)"; exit 1; }
echo "- $(date +%Y-%m-%d) $(date +%H:%M) perf-scaling (4b00da): VM $VMID BOOKED ~2.5 h: page writer PR test: Proxmox snapshot pw-claude; test haiku packages (main kernel, then main + fix), stress-ng revio/filerace hang tests (KDL via sendkey + resets if it hangs), dd/hdd write throughput; ROLLBACK + snapshot delete at the end." >> $C
$PV POST $Q/snapshot -d snapname=pw-claude -d description=perf-scaling-page-writer-pr > /dev/null; snapwait pw-claude present || { echo "snapshot failed"; exit 1; }; echo snapshot-ok
if [ $VMID = 108 ]; then
	LAP="timeout 600 ssh -o LogLevel=ERROR -o ConnectTimeout=10 user@192.168.250.130"
	$V 'mkdir -p ~/pw'
	for n in base pw1; do $LAP "cat ~/perf/pkg/haiku-pw-$n.hpkg" | $V "cat > ~/pw/haiku-pw-$n.hpkg && md5sum ~/pw/haiku-pw-$n.hpkg | cut -c1-8"; done
fi
KM=$($V "cd $PKDIR && for n in base pw1; do rm -rf k1 && mkdir k1 && package extract -C k1 haiku-pw-\$n.hpkg $KF && echo \"\$n \$(md5sum k1/$KF | cut -c1-8)\"; done; rm -rf k1")
echo "$KM"
boot_into() {	# <variant>
	local km=$(echo "$KM" | awk -v n=$1 '$1==n {print $2}')
	$V "pkgman install -y $PKDIR/haiku-pw-$1.hpkg 2>&1 | tail -1"
	$V 'shutdown -r' > /dev/null 2>&1; sleep 60
	for i in $(seq 1 60); do K=$($V "md5sum /boot/system/$KF | cut -c1-8" 2>/dev/null); [ "$K" = "$km" ] && { echo "booted $1 ($K)"; sleep 30; return 0; }; sleep 10; done
	echo "FAILED to boot $1 (got '$K')"; return 1
}
STALLS=0
runit() {	# <variant> <label> <stress-ng args>
	local var=$1 lab=$2; shift 2
	$V "cd ~ && rm -rf ~/soak && mkdir -p ~/soak && nohup $SN stress-ng $* --timeout 30s --verify --temp-path ~/soak --metrics-brief > ~/pw-run.log 2>&1 < /dev/null & echo started-$lab" > /dev/null
	local t0=$(date +%s) fails=0
	for i in $(seq 1 30); do sleep 10
		if up; then fails=0; else fails=$((fails+1)); fi
		[ $fails -ge 4 ] && break
		[ $(( $(date +%s)-t0 )) -gt 40 ] && [ $fails = 0 ] && $V "ps | grep -c '[s]tress-ng'" | grep -qx 0 && break
	done
	if [ $fails -ge 4 ]; then
		STALLS=$((STALLS+1)); echo "  $var $lab: HANG (vmcpu=$(vmcpu)) at t+$(( $(date +%s)-t0 ))s"
		key alt-sysrq-d; sleep 8; key ret; sleep 3
		type_line "running"; type_line "bt" 10; type_line "cpu 1"; type_line "bt" 10; type_line "cpu 0"; type_line "ready" 10
		$PV POST $Q/status/reset > /dev/null; waitup 60 40 || { echo "  not up after reset"; return 1; }
		$V 'cat /var/log/previous_syslog' > $P/pw$VMID-$var-$lab-previous_syslog.txt; return 0
	fi
	echo "  $var $lab: ok $(( $(date +%s)-t0 ))s; $($V 'grep -E "metrc.*(revio|filerace) " ~/pw-run.log | awk "{printf \"%s %s/s \", \$4, \$9}"; grep -c "failed: 0" ~/pw-run.log | sed "s/^/clean=/"') vnode-busy=$($V 'grep -c "is busy" /var/log/syslog')"
}
bench() {	# <variant>
	$V "cd ~ && rm -f ~/big && sync; S=\$(date +%s%N); dd if=/dev/zero of=~/big bs=1M count=1024 2>/dev/null; sync; E=\$(date +%s%N); echo \"  $1 dd 1GiB+sync: \$(( (E-S)/1000000 )) ms\"; rm -f ~/big; sync
	rm -rf ~/soak && mkdir -p ~/soak && timeout 120 $SN stress-ng --hdd 2 --hdd-bytes 256m -t 30 --temp-path ~/soak --metrics-brief 2>&1 | grep -E 'metrc.* hdd ' | awk '{print \"  $1 hdd bogo/s \" \$9}'; rm -rf ~/soak; sync"
}
for var in base pw1; do
	echo "======== $var"
	boot_into $var || { up || { echo "VM NOT UP"; break; }; continue; }
	bench $var
	for n in 1 2 3 4 5; do runit $var revio$n --revio 2; done
	for n in 1 2; do runit $var mix$n --revio 2 --filerace 2; done
	runit $var revio4x --revio 4
	bench $var
	echo "  $var hangs so far: $STALLS"
done
echo "======== cleanup: rollback"
$PV POST $Q/snapshot/pw-claude/rollback > /dev/null; sleep 20
for i in $(seq 1 30); do st=$($PV GET $Q/status/current 2>/dev/null | grep -o '"status":"[^"]*"' | cut -d'"' -f4); [ "$st" = running ] && break; [ "$st" = stopped ] && { $PV POST $Q/status/start > /dev/null; sleep 10; }; sleep 5; done; echo "vm status $st"
waitup 30 30 && $V "md5sum /boot/system/$KF | cut -c1-8; uname -v" || echo "VM $VMID NOT UP after rollback"
$PV DELETE $Q/snapshot/pw-claude > /dev/null; snapwait pw-claude absent && echo snapshot-deleted
up && echo "- $(date +%Y-%m-%d) $(date +%H:%M) perf-scaling (4b00da): VM $VMID RELEASED (rolled back to the 2732 nightly, snapshot pw-claude deleted, nothing of mine running)." >> $C || echo "VM $VMID not released (unreachable)"
echo ALL-DONE
