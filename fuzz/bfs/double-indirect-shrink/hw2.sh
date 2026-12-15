# hw2.sh <vmid> <sshscript> <tag> <remote out file> <remote command...>: run detached; on hang: registers, reset, previous_syslog
# Only a VM that does not answer ssh counts as hung; a missing log means that the command did not start.
S0=/c/Users/Alan/AppData/Local/Temp/claude/ca7dd5780012f1f0/6fd6e46e-2c50-4c23-87e4-b7a3508b9f30/scratchpad
S=/c/Users/Alan/AppData/Local/Temp/claude/s/075058039172/scratchpad
VM=$1; V="$S/$2"; TAG=$3; RO=$4; shift 4; O=$S/bfsidx/$TAG.txt
# an unquoted ~ was expanded to the local home directory: undo that
CMD=$(echo "$*" | sed "s#$HOME/#~/#g"); RO=$(echo "$RO" | sed "s#$HOME/#~/#g")
v() { timeout ${T:-60} sh $V "$@" 2>&1 | grep -v "post-quantum\|store now\|pq.html"; }
pve() { sh $S0/pve/pve.sh "$@"; }
v "rm -f $RO; mv /var/log/previous_syslog /var/log/previous_syslog.old 2>/dev/null; md5sum /boot/system/kernel_x86* /boot/system/add-ons/kernel/file_systems/bfs | cut -c1-8; (nohup $CMD > /dev/null 2>&1 &); echo started: '$CMD'" > $O
dead=0; nolog=0
for i in $(seq 1 2000); do
	sleep 15
	out=$(timeout 20 sh $V "echo ALIVE; cat $RO 2>/dev/null" 2>/dev/null)
	if echo "$out" | grep -q "^ALIVE"; then
		dead=0; out=$(echo "$out" | grep -v "^ALIVE")
		echo "$out" | grep -q "DONE" && { echo "$out" >> $O; break; }
		if [ -z "$out" ]; then
			nolog=$((nolog+1)); [ $nolog -ge 12 ] && { echo "NOT STARTED: no log after 3 min" >> $O; break; }
		fi
		last=$out
	else
		dead=$((dead+1))
		if [ $dead -ge 4 ]; then
			echo "HANG $(date +%T); last progress:" >> $O; echo "$last" >> $O
			pve POST /nodes/pve/qemu/$VM/monitor --data-urlencode "command=info registers -a" | tr -d '"' | sed 's/\\r\\n/\n/g' | grep -E "^CPU|^[RE]IP" >> $O
			pve POST /nodes/pve/qemu/$VM/status/reset > /dev/null; sleep 60
			for j in $(seq 1 40); do timeout 20 sh $V true 2>/dev/null && break; sleep 3; done
			v "cat $RO; ls -la /var/log/previous_syslog; grep -a -v PageWriteWrapper /var/log/previous_syslog | tail -n 60" | sed 's/\x1b\[[0-9;]*m//g' >> $O
			break
		fi
	fi
done
echo "HW-DONE $TAG" >> $O; tail -n 3 $O
