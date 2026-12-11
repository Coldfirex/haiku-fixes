#!/bin/bash
# run-systest.sh 108|109 : libnetapi system test inside a Proxmox snapshot.
# snapshot -> stock checks -> install fixed lib -> reboot -> fixed checks +
# soak -> roll back -> delete the snapshot. Runs from Windows (Git Bash).
VM=$1
S=/c/Users/Alan/AppData/Local/Temp/claude/ca7dd5780012f1f0/6fd6e46e-2c50-4c23-87e4-b7a3508b9f30/scratchpad
D=$S/hf/libnetapi-audit/systest
P=$S/pve
SNAP=libnetapi-systest
export SSH_ASKPASS=$S/askpass.sh SSH_ASKPASS_REQUIRE=force DISPLAY=:0
if [ $VM = 108 ]; then IP=192.168.250.133; V="$S/vm.sh"; else IP=192.168.250.136; V="$S/vm109.sh"; fi
OUT=$D/results-$VM.txt
log() { echo "[$(date +%H:%M:%S)] $*" | tee -a $OUT; }
vm() { $V "$@" 2>&1 | grep -v "WARNING: connection\|store now\|server may need"; }

pve_task() {
	# Run a Proxmox API call and wait for the task it starts.
	local r upid
	r=$(sh $P/pve.sh "$@")
	upid=$(echo "$r" | grep -o '"data":"UPID[^"]*"' | cut -d'"' -f4)
	[ -n "$upid" ] || { log "pve call gave no task: $r"; return 1; }
	for i in $(seq 1 90); do
		st=$(sh $P/pve.sh GET "/nodes/pve/tasks/$(echo $upid | sed 's/:/%3A/g')/status")
		echo "$st" | grep -q '"status":"stopped"' && { echo "$st" | grep -o '"exitstatus":"[^"]*"'; return 0; }
		sleep 5
	done
	log "task $upid did not finish"; return 1
}

wait_ssh() {
	for i in $(seq 1 60); do
		vm 'echo up' | grep -q '^up' && return 0
		sleep 10
	done
	return 1
}

# Run a systest.sh phase in the background on the VM (it may restart
# net_server, which can drop the ssh session) and poll until it finishes.
remote() {
	local name=$1; shift
	vm "cd ~/nltest/systest && nohup bash -c 'bash systest.sh $* > $name.out 2>&1; echo __DONE__ >> $name.out' > /dev/null 2>&1 &"
	for i in $(seq 1 240); do
		sleep 15
		vm "tail -1 ~/nltest/systest/$name.out" | grep -q __DONE__ && break
	done
	vm "cat ~/nltest/systest/$name.out" >> $OUT
}

: > $OUT
log "VM $VM system test"
if [ $VM = 108 ]; then LIBS="~/nltest/build/fixed/lib"; else LIBS="~/nltest32/lib-gcc2-fixed ~/nltest32/lib-x86-fixed"; fi

# Ship the scripts and build the lookup helper (gcc2 on VM 109).
vm 'mkdir -p ~/nltest/systest'
scp -q -o StrictHostKeyChecking=no $D/systest.sh $D/resolve.cpp user@$IP:nltest/systest/
vm 'cd ~/nltest/systest && g++ -o resolve resolve.cpp -lbnetapi -lbe && echo resolve built' | tee -a $OUT
if [ $VM = 109 ]; then
	# The soak uses the 32-bit stress binaries.
	vm 'ls ~/nltest32/bin-gcc2/dnsconc ~/nltest32/bin-gcc2/smsoak' | tee -a $OUT
fi

log "sync + snapshot $SNAP"
vm 'sync'
pve_task POST /nodes/pve/qemu/$VM/snapshot --data-urlencode snapname=$SNAP \
	--data-urlencode "description=libnetapi system test (Claude mc-d245a2, 2026-12-10); delete after" | tee -a $OUT || exit 1

log "phase: stock"
remote stock check stock
remote stock-disabled disabled stock

log "install fixed library and reboot"
vm "bash ~/nltest/systest/systest.sh install $LIBS" | tee -a $OUT
vm 'sync; (sleep 2; shutdown -r) > /dev/null 2>&1 &'
sleep 60
wait_ssh || { log "VM did not come back after reboot"; }
log "back up after reboot"

log "phase: fixed"
remote fixed check fixed
remote fixed-disabled disabled fixed
remote soak soak 20

log "roll back to $SNAP"
pve_task POST /nodes/pve/qemu/$VM/snapshot/$SNAP/rollback | tee -a $OUT
sleep 5
sh $P/pve.sh GET /nodes/pve/qemu/$VM/status/current | grep -o '"status":"[a-z]*"' | tee -a $OUT
sh $P/pve.sh GET /nodes/pve/qemu/$VM/status/current | grep -q '"status":"running"' \
	|| pve_task POST /nodes/pve/qemu/$VM/status/start | tee -a $OUT
sleep 60
wait_ssh && log "VM back after rollback"
vm 'ls /boot/system/non-packaged/lib/libbnetapi.so 2>&1; ls /boot/system/non-packaged/lib/x86/libbnetapi.so 2>&1' | tee -a $OUT
log "delete snapshot $SNAP"
pve_task DELETE /nodes/pve/qemu/$VM/snapshot/$SNAP | tee -a $OUT
sh $P/pve.sh GET /nodes/pve/qemu/$VM/snapshot | grep -o '"name":"[^"]*"' | tee -a $OUT
log "done"
