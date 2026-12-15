#!/bin/bash
# nvtest4.sh <108|109>: VM, under snapshot perf-claude, main + #1361 without and with the nvme_disk fix.
# QEMU NVMe drive: writes to 300 MiB and reads of 400 MiB fail with EIO (blkdebug).
P=/c/Users/Alan/AppData/Local/Temp/claude/s/113777346972/scratchpad; O=$P/nvme4; mkdir -p $O
ID=$1; if [ "$ID" = 108 ]; then IP=192.168.250.133; KF=kernel_x86_64; PK="~/pb/haiku-2914nv"; elif [ "$ID" = 109 ]; then IP=192.168.250.136; KF=kernel_x86; PK="~/perf32/haiku-nv"; else exit 1; fi; O=$O-$ID; mkdir -p $O
export SSH_ASKPASS=$P/askpass.sh SSH_ASKPASS_REQUIRE=force DISPLAY=:0
V="timeout 600 ssh -o LogLevel=ERROR -o ConnectTimeout=10 -o ServerAliveInterval=15 user@$IP"
R="timeout 300 ssh -i $HOME/.ssh/proxmox_root_ed25519 -o IdentitiesOnly=yes root@192.168.250.240"
D=/var/lib/vz/images/$ID
up() { [ "$(timeout 25 ssh -o LogLevel=ERROR -o ConnectTimeout=10 user@$IP 'echo up' 2>/dev/null)" = up ]; }
waitup() { for i in $(seq 1 25); do sleep 8; up && return 0; done; return 1; }
$R "qm listsnapshot $ID" | grep -q perf-claude || { echo "no snapshot"; exit 1; }
$R "mkdir -p $D; rm -f $D/perf-claude.raw; truncate -s 1G $D/perf-claude.raw; printf '[inject-error]\nevent = \"write_aio\"\nerrno = \"5\"\nsector = \"614400\"\n\n[inject-error]\nevent = \"read_aio\"\nerrno = \"5\"\nsector = \"819200\"\n' > $D/perf-claude.conf; cat $D/perf-claude.conf"
start() {	# <plain|err>
	local f=$D/perf-claude.raw; [ $1 = err ] && f=blkdebug:$D/perf-claude.conf:$D/perf-claude.raw
	$R "qm stop $ID; sleep 2; qm set $ID --args '-drive file=$f,if=none,id=nvmtest,format=raw -device nvme,serial=nvmclaude,drive=nvmtest -serial file:$D/perf-claude-serial.log' > /dev/null && qm start $ID" 2>&1 | grep -viE "warning|^$"
	for t in 1 2 3 4; do waitup && return; echo "  boot stuck, power cycling"; $R "qm stop $ID; sleep 2; qm start $ID" > /dev/null 2>&1; done
	waitup || { echo "VM did not boot 5 times"; exit 1; }
}
round() {	# <variant> <n> <plain|err>
	$V 'mkfs -t bfs -q /dev/disk/nvme/0/raw nvt > /dev/null 2>&1; mkdir -p /nvt 2>/dev/null; mount -t bfs /dev/disk/nvme/0/raw /nvt 2>&1 || exit 1; sync
	head -c 64m /dev/urandom > ~/nvt/r; nohup sh -c "(for i in 1 2 3 4 5 6 7 8 9 10 11 12 13 14; do cat ~/nvt/r; done) > /nvt/big; echo write rc=\$?; sync; echo sync rc=\$?; unmount /nvt; echo unmount rc=\$?; echo ROUND-END" > ~/nvt/round.log 2>&1 < /dev/null & sleep 1' 2>&1 | sed "s/^/  /"
	local f=0 end=0; for i in $(seq 1 45); do sleep 6
		if up; then f=0; $V 'grep -q ROUND-END ~/nvt/round.log' && { end=1; break; }; else f=$((f+1)); [ $f -ge 4 ] && break; fi; done
	if [ $f -ge 4 ]; then
		sleep 5; $R "cat $D/perf-claude-serial.log" > $O/serial-$1-$3-$2.log
		echo "[$1 $3 $2] VM DOWN: $(grep -aE 'PANIC|panic' $O/serial-$1-$3-$2.log | head -2 | tr '\n' ' ')"; return 1
	fi
	echo "[$1 $3 $2] $($V 'cat ~/nvt/round.log | tr "\n" ";"; echo; grep -a "nvme_disk" /var/log/syslog | grep -aE "failed|error" | wc -l | sed "s/^/  driver error lines: /"')"
	[ $end = 1 ] || { echo "[$1 $3 $2] STUCK but reachable: VM left as it is for backtraces"; exit 2; }
}
$V 'mkdir -p ~/nvt'; tr -d '\r' < $P/bouncefail.c | $V 'cat > ~/nvt/bouncefail.c && $([ $(uname -m) = x86_64 ] || echo setarch x86) gcc -O2 -o ~/nvt/bouncefail ~/nvt/bouncefail.c' || exit 1
for v in ${VARIANTS:-base fix}; do
	$V "pkgman install -y $PK$v.hpkg $([ $ID = 108 ] && echo "~/pb/haiku_devel-2914.hpkg") 2>&1 | grep -E 'grade|problem'"; $V 'sync; shutdown' > /dev/null 2>&1; sleep 25
	start err; echo "[$v] running $($V "md5sum /system/$KF /system/add-ons/kernel/drivers/disk/nvme_disk | cut -c1-8; ls /dev/disk/nvme/0" | tr '\n' ' ')"
	for b in 1 2 3; do out=$($V "~/nvt/bouncefail /dev/disk/nvme/0/raw 314572800 419430400" 2>&1); echo "$out" | sed "s/^/[$v bounce $b] /"; echo "$out" | grep -q BOUNCE-END || { sleep 8; $R "cat $D/perf-claude-serial.log" > $O/serial-$v-bounce-$b.log; echo "[$v bounce $b] NOT FINISHED: $(grep -aE "PANIC|panic|unhandled|fault" $O/serial-$v-bounce-$b.log | head -3 | tr "\n" " ")"; }; start err; done
	start plain; round $v 1 plain || exit 1
	for n in $(seq 1 ${ROUNDS:-4}); do start err; round $v $n err; done
	start plain
done
echo NVTEST4-DONE
