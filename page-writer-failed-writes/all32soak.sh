#!/bin/bash
# all32soak.sh <kernel md5> <bfs md5> <usb_disk md5> [secs]: VM 109: install haiku-all32.hpkg, prove every file is loaded, soak; on a stall take stacks (KDL).
P=/c/Users/Alan/AppData/Local/Temp/claude/s/113777346972/scratchpad; cd $P; export SSH_ASKPASS=$P/askpass.sh SSH_ASKPASS_REQUIRE=force DISPLAY=:0
V="timeout 60 ssh -o LogLevel=ERROR -o ConnectTimeout=10 user@192.168.250.136"; R="timeout 300 ssh -i $HOME/.ssh/proxmox_root_ed25519 -o IdentitiesOnly=yes root@192.168.250.240"; SL=/var/lib/vz/images/109/perf-claude-serial.log
[ $# -ge 3 ] || exit 1; $R 'qm listsnapshot 109' | grep -q perf-claude || { echo "no snapshot"; exit 1; }
$V "pkgman install -y ~/perf32/haiku-all32.hpkg 2>&1 | grep -E 'grade|problem|requires'; sync"
$R "mkdir -p /var/lib/vz/images/109; A=\$(qm config 109 | sed -n 's/^args: //p'); case \"\$A\" in *perf-claude-serial*) ;; *) qm set 109 --args \"\$A -serial file:$SL\" > /dev/null;; esac; qm shutdown 109 --timeout 90 --forceStop 1 > /dev/null 2>&1; qm start 109; qm status 109" 2>&1 | tail -1
for i in $(seq 1 40); do sleep 8; [ "$($V 'echo up' 2>/dev/null)" = up ] && break; done
L=$($V 'md5sum /boot/system/kernel_x86 /boot/system/add-ons/kernel/file_systems/bfs /boot/system/add-ons/kernel/boot/usb_disk | cut -c1-8 | tr "\n" " "; uname -v'); echo "loaded: $L"; case "$L" in "$1 $2 $3 "*) ;; *) echo "WRONG FILES, stopping"; exit 1;; esac
tr -d '\r' < all32-remote.sh | $V 'cat > ~/all32-remote.sh'; $V "rm -f ~/pwsoak.log; nohup bash ~/all32-remote.sh ${4:-300} > /dev/null 2>&1 < /dev/null & sleep 1"
stacks() { echo "STALL: taking stacks"; B=$($R "wc -c < $SL"); $R 'qm sendkey 109 alt-sysrq-d'; sleep 3; bash kdl.sh 109 "threads"; sleep 3
	IDS=$($R "tail -c +$B $SL" | tr -d '\033\r' | awk '/^0x/ && /page writer|undertaker|notifier|log flusher|checkfs|stress-ng|  cp|  rm|  sync|unmount/{print $2}' | head -40); for t in $IDS; do bash kdl.sh 109 "bt $t"; done; $R "tail -c +$B $SL" | tr -d '\033\r' > all32-stacks.txt; echo "stacks in all32-stacks.txt ($(wc -l < all32-stacks.txt) lines); VM left in KDL"; exit 1; }
last=; same=0; f=0; for i in $(seq 1 260); do sleep 15; O=$($V 'cat ~/pwsoak.log; ls -la ~/pwsoak-*.log | tail -2' 2>/dev/null) && f=0 || f=$((f+1)); [ $f -ge 12 ] && stacks
	echo "$O" | grep -q SOAK-END && break; echo "$O" | grep -q SOAK-STALL && stacks; [ "$O" = "$last" ] && same=$((same+1)) || same=0; last=$O; [ $same -ge 50 ] && stacks; done
$V 'cat ~/pwsoak.log'; $R "for s in PANIC 'failed to write' 'is busy!'; do echo \"\$s: \$(grep -ac \"\$s\" $SL)\"; done"; echo ALL32SOAK-DONE
