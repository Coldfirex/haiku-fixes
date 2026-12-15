#!/bin/bash
# nvtest.sh: VM 108, under snapshot nvme-claude. Test haiku packages (2732 nightly + nvme_disk base/fix) and a QEMU NVMe
# drive whose writes to one sector (700 MiB) fail with EIO (blkdebug). Writes a 900 MiB file through the file cache.
P=/c/Users/Alan/AppData/Local/Temp/claude/s/113777346972/scratchpad; O=$P/nvme-kdl
export SSH_ASKPASS=$P/askpass.sh SSH_ASKPASS_REQUIRE=force DISPLAY=:0
V="timeout 600 ssh -o LogLevel=ERROR -o ConnectTimeout=10 -o ServerAliveInterval=15 user@192.168.250.133"
R="timeout 300 ssh -i $HOME/.ssh/proxmox_root_ed25519 -o IdentitiesOnly=yes root@192.168.250.240"
D=/var/lib/vz/images/108
up() { [ "$(timeout 25 ssh -o LogLevel=ERROR -o ConnectTimeout=10 user@192.168.250.133 'echo up' 2>/dev/null)" = up ]; }
waitup() { for i in $(seq 1 40); do sleep 8; up && return 0; done; return 1; }
$R 'qm listsnapshot 108' | grep -q nvme-claude || { echo "no snapshot"; exit 1; }
cat $P/vm108-args.orig
$R "sed -i s/1433600/614400/ $D/nvme-claude.conf; grep sector $D/nvme-claude.conf" || exit 1
start() {	# <plain|err>
	local f=$D/nvme-claude.raw; [ $1 = err ] && f=blkdebug:$D/nvme-claude.conf:$D/nvme-claude.raw
	$R "qm stop 108; sleep 2; qm set 108 --args '-drive file=$f,if=none,id=nvmtest,format=raw -device nvme,serial=nvmclaude,drive=nvmtest -serial file:$D/nvme-claude-serial.log' > /dev/null && qm start 108" 2>&1 | grep -viE "warning|^$"
	for t in 1 2 3 4; do waitup && return; echo "  boot stuck, power cycling"; $R "qm stop 108; sleep 2; qm start 108" > /dev/null 2>&1; done
	waitup || { echo "VM did not boot 5 times"; exit 1; }
}
round() {	# <variant> <n> <plain|err>
	$V 'mkfs -t bfs -q /dev/disk/nvme/0/raw nvt > /dev/null 2>&1; mkdir -p /nvt 2>/dev/null; mount -t bfs /dev/disk/nvme/0/raw /nvt 2>&1 || exit 1; df /nvt | grep -i "total blocks"; sync
	head -c 64m /dev/urandom > ~/nvt/r; nohup sh -c "(for i in 1 2 3 4 5 6 7 8 9 10 11 12 13 14; do cat ~/nvt/r; done) > /nvt/big; echo write rc=\$?; sync; echo sync rc=\$?; unmount /nvt; echo unmount rc=\$?; sleep 1; mount -t bfs /dev/disk/nvme/0/raw /nvt; for i in 1 2 3 4 5 6 7 8 9 10 11 12 13 14; do cat ~/nvt/r; done | cmp - /nvt/big && echo content same after remount; unmount /nvt; echo ROUND-END" > ~/nvt/round.log 2>&1 < /dev/null & sleep 1' 2>&1 | sed "s/^/  /"
	local f=0; for i in $(seq 1 45); do sleep 6
		if up; then f=0; $V 'grep -q ROUND-END ~/nvt/round.log' && break; else f=$((f+1)); [ $f -ge 4 ] && break; fi; done
	if [ $f -ge 4 ]; then
		sleep 5; $R "cat $D/nvme-claude-serial.log" > $O/serial-$1-$3-$2.log
		echo "[$1 $3 $2] VM DOWN"; grep -anE -A32 "PANIC" $O/serial-$1-$3-$2.log | head -45; grep -a nvme_disk $O/serial-$1-$3-$2.log | tail -6; return 1
	fi
	echo "[$1 $3 $2] $($V 'cat ~/nvt/round.log | tr "\n" ";"; echo; grep -a "nvme_disk" /var/log/syslog | grep -aE "failed" | tail -3')"
}
start plain
for v in fix base; do
	$V "pkgman install -y ~/nvt/haiku-nv-$v.hpkg 2>&1 | grep -E 'grade|problem'"; $V 'sync; shutdown' > /dev/null 2>&1; sleep 25
	start plain; echo "[$v] driver $($V 'md5sum /system/add-ons/kernel/drivers/disk/nvme_disk | cut -c1-8; ls /dev/disk/nvme/0' | tr '\n' ' ')"
	round $v 1 plain || { echo "[$v] control failed"; continue; }
	for n in 1 2; do start err; round $v $n err; done
	start plain	# reboot cleanly before switching packages
done
echo NVTEST-DONE
