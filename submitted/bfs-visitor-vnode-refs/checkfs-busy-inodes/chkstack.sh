#!/bin/bash
# chkstack.sh [out]: VM 109: catch checkfs while it waits for a busy inode, take the stacks in KDL, continue.
P=/c/Users/Alan/AppData/Local/Temp/claude/s/113777346972/scratchpad; cd $P; export SSH_ASKPASS=$P/askpass.sh SSH_ASKPASS_REQUIRE=force DISPLAY=:0; OUT=${1:-chkstack.txt}
S="ssh -o LogLevel=ERROR -o ConnectTimeout=10 -o ServerAliveInterval=0 user@192.168.250.136"; R="timeout 60 ssh -i $HOME/.ssh/proxmox_root_ed25519 -o IdentitiesOnly=yes root@192.168.250.240"; SL=/var/lib/vz/images/109/perf-claude-serial.log
for i in $(seq 1 40); do [ "$(timeout 20 $S 'echo up' 2>/dev/null)" = up ] && break; sleep 8; done; sleep 15
timeout 30 $S 'md5sum /boot/system/kernel_x86 | cut -c1-8; cat > ~/stallwatch.py' < stallwatch.py; U=$(timeout 20 $S 'ps -a | grep "vnode undertaker"'); echo "$U"; U=$(echo "$U" | grep -oE "[0-9]+" | head -1)
got=0; while read -r l; do echo "$l"; case "$l" in STALL*) [ $got -ge 1 ] && continue; C=$(echo "$l" | awk '{print $2}'); B=$($R "qm sendkey 109 alt-sysrq-d; wc -c < $SL"); sleep 3
	bash kdl.sh 109 "bt $C" "bt $U" "thread $U" < /dev/null; sleep 3; $R "tail -c +$B $SL" < /dev/null | tr -d '\033\r' >> $OUT; bash kdl.sh 109 "bt 97" "threads" < /dev/null; sleep 5; $R "tail -c +$B $SL" < /dev/null | tr -d "\033\r" > $OUT; got=$((got+1)); echo "stacks $got taken, VM left in KDL: roll back"; break;; esac; done < <(timeout 900 $S 'python3 ~/stallwatch.py 5')
wc -l $OUT; echo CHKSTACK-DONE
