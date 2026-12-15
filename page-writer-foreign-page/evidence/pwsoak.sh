#!/bin/bash
# pwsoak.sh: install the page writer test package on VM 108 (snapshot perf-claude), run the soak, report hangs.
P=/c/Users/Alan/AppData/Local/Temp/claude/s/113777346972/scratchpad; cd $P
export SSH_ASKPASS=$P/askpass.sh SSH_ASKPASS_REQUIRE=force DISPLAY=:0
V="timeout 600 ssh -o LogLevel=ERROR -o ConnectTimeout=10 -o ServerAliveInterval=15 user@192.168.250.133"
R="timeout 300 ssh -i $HOME/.ssh/proxmox_root_ed25519 -o IdentitiesOnly=yes root@192.168.250.240"
up() { [ "$(timeout 25 ssh -o LogLevel=ERROR -o ConnectTimeout=10 user@192.168.250.133 'echo up' 2>/dev/null)" = up ]; }
$R 'qm listsnapshot 108' | grep -q perf-claude || { echo "no snapshot"; exit 1; }
$V "pkgman install -y ~/pb/haiku-2914$PKG.hpkg 2>&1 | grep -E 'grade|problem'; sync; shutdown -r"; sleep 70
for t in 1 2 3 4; do for i in $(seq 1 15); do up && break 2; sleep 8; done; echo "boot stuck, power cycling"; $R "qm stop 108; sleep 2; qm start 108" > /dev/null 2>&1; done
$V 'md5sum /boot/system/kernel_x86_64 | cut -c1-8' | grep -q "$KSUM" || { echo "WRONG KERNEL"; exit 1; }
tr -d '\r' < pwsoak-remote.sh | $V 'cat > ~/pwsoak-remote.sh'; $V "nohup bash ~/pwsoak-remote.sh ${1:-300} > /dev/null 2>&1 < /dev/null & sleep 1"
f=0; for i in $(seq 1 400); do sleep 15; if up; then f=0; $V 'grep -q SOAK-END ~/pwsoak.log' && break; else f=$((f+1)); [ $f -ge 16 ] && { echo "VM NOT ANSWERING for 4+ min at poll $i: left as it is"; $R 'qm status 108; tail -c 3000 /var/lib/vz/images/108/perf-claude-serial.log'; exit 1; }; fi; done
$V 'cat ~/pwsoak.log'; echo PWSOAK-DONE
