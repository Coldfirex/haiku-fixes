#!/bin/bash
# serial-systest.sh: PR 1078 review: tcsendbreak/tcdrain/tcflush on pc_serial (QEMU 16550) on VM 108, stock vs the
# PR's generic tty module. Inside Proxmox snapshot tty-serial-test; rollback (also removes serial0 and the kernel setting) and delete after.
S=/c/Users/Alan/AppData/Local/Temp/claude/ca7dd5780012f1f0/6fd6e46e-2c50-4c23-87e4-b7a3508b9f30/scratchpad
F=$S/hf/submitted/tty-tcdrain-break; P=$S/pve; VM=108; SNAP=tty-serial-test; OUT=$F/serial-systest-results.txt
export SSH_ASKPASS=$S/askpass.sh SSH_ASKPASS_REQUIRE=force DISPLAY=:0
log() { echo "[$(date +%H:%M:%S)] $*" | tee -a $OUT; }
vm() { $S/vm.sh "$@" 2>&1 | grep -v "WARNING: connection\|store now\|server may need\|vulnerable\|upgraded"; }
task() { local r upid st; r=$(sh $P/pve.sh "$@"); upid=$(echo "$r" | grep -o '"data":"UPID[^"]*"' | cut -d'"' -f4)
	[ -n "$upid" ] || { log "pve: $r"; return 1; }
	for i in $(seq 1 90); do st=$(sh $P/pve.sh GET "/nodes/pve/tasks/$(echo $upid | sed 's/:/%3A/g')/status")
		echo "$st" | grep -q '"status":"stopped"' && { echo "$st" | grep -o '"exitstatus":"[^"]*"'; return 0; }; sleep 4; done; return 1; }
state() { sh $P/pve.sh GET /nodes/pve/qemu/$VM/status/current | grep -o '"status":"[a-z]*"' | cut -d'"' -f4; }
wait_ssh() { for i in $(seq 1 60); do vm 'echo up' | grep -q '^up' && return 0; sleep 10; done; return 1; }
coldboot() { task POST /nodes/pve/qemu/$VM/status/shutdown | tee -a $OUT; for i in $(seq 1 30); do [ "$(state)" = stopped ] && break; sleep 4; done
	[ "$(state)" = stopped ] || task POST /nodes/pve/qemu/$VM/status/stop | tee -a $OUT
	task POST /nodes/pve/qemu/$VM/status/start | tee -a $OUT; sleep 40; wait_ssh || log "no ssh after boot"; }
run() { vm 'cd ~/sertest; echo "tty module: $(listimage 1 | grep -o "/[^ ]*generic/tty" | head -1)"; d=$(ls /dev/ports | head -1); echo "device: /dev/ports/$d"; [ -n "$d" ] && ./serialtest /dev/ports/$d' | tee -a $OUT; }

: > $OUT
log "VM $VM serial test, PR 1078"
vm 'mkdir -p ~/sertest'; scp -q -o StrictHostKeyChecking=no $F/serialtest.c user@192.168.250.133:sertest/
vm 'cd ~/sertest && gcc -O1 -o serialtest serialtest.c && echo built; cp ~/t15585/allsrc/generated/objects/haiku/x86_64/release/add-ons/kernel/generic/tty/tty ~/sertest/tty-pr1078 && md5sum ~/sertest/tty-pr1078 /boot/system/add-ons/kernel/generic/tty | cut -c1-8' | tee -a $OUT
vm sync; log "snapshot $SNAP"
task POST /nodes/pve/qemu/$VM/snapshot --data-urlencode snapname=$SNAP --data-urlencode "description=PR 1078 serial test (Claude mc-d245a2, 2026-12-11); delete after" | tee -a $OUT || exit 1
log "kernel serial debug output off (pc_serial skips the debug port), add serial0 (socket), cold boot"
vm "printf '\\nserial_debug_output false\\n' >> /boot/home/config/settings/kernel/drivers/kernel && tail -2 /boot/home/config/settings/kernel/drivers/kernel" | tee -a $OUT
sh $P/pve.sh PUT /nodes/pve/qemu/$VM/config --data-urlencode serial0=socket | tee -a $OUT; echo >> $OUT
sh $P/pve.sh GET /nodes/pve/qemu/$VM/config | grep -o '"serial0":"[^"]*"' | tee -a $OUT
coldboot; vm 'ls -la /dev/ports/' | tee -a $OUT
log "phase: stock tty module"; run
log "install the PR's tty module (non-packaged) and reboot"
vm 'mkdir -p /boot/system/non-packaged/add-ons/kernel/generic && cp ~/sertest/tty-pr1078 /boot/system/non-packaged/add-ons/kernel/generic/tty && sync && echo installed' | tee -a $OUT
vm '(sleep 2; shutdown -r) > /dev/null 2>&1 &'; sleep 60; wait_ssh || log "no ssh after reboot"
log "phase: PR 1078 tty module"; run
log "pty check with the PR module (tty_termios-style): openpty + tcdrain + tcflush"
vm 'cd ~/sertest; ls /dev/pt/ | head -2' | tee -a $OUT
log "roll back to $SNAP"
task POST /nodes/pve/qemu/$VM/snapshot/$SNAP/rollback | tee -a $OUT; sleep 5
[ "$(state)" = running ] || task POST /nodes/pve/qemu/$VM/status/start | tee -a $OUT
sleep 40; wait_ssh && log "VM back after rollback"
sh $P/pve.sh GET /nodes/pve/qemu/$VM/config | grep -c '"serial0"' | sed 's/^/serial0 entries in config after rollback: /' | tee -a $OUT
vm 'ls /boot/system/non-packaged/add-ons/kernel/generic/tty 2>&1; ls /dev/ports/ 2>&1' | tee -a $OUT
log "delete snapshot $SNAP"; task DELETE /nodes/pve/qemu/$VM/snapshot/$SNAP | tee -a $OUT
sh $P/pve.sh GET /nodes/pve/qemu/$VM/snapshot | grep -o '"name":"[^"]*"' | tee -a $OUT
log done
