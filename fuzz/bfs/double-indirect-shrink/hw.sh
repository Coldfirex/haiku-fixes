# hw.sh <vmid> <sshscript> <tag> <N>: run vchk.sh N; on hang: registers, QEMU reset (keeps RAM), fetch previous_syslog
S0=/c/Users/Alan/AppData/Local/Temp/claude/ca7dd5780012f1f0/6fd6e46e-2c50-4c23-87e4-b7a3508b9f30/scratchpad
S=/c/Users/Alan/AppData/Local/Temp/claude/s/075058039172/scratchpad
VM=$1; V="$S/$2"; TAG=$3; N=$4; O=$S/bfsidx/$TAG.txt
v() { timeout ${T:-60} sh $V "$@" 2>&1 | grep -v "post-quantum\|store now\|pq.html"; }
pve() { sh $S0/pve/pve.sh "$@"; }
cat $S/bfsidx/vchk.sh | v "cat > ~/tk/vchk.sh; rm -f ~/tk/vchk.out; mv /var/log/previous_syslog /var/log/previous_syslog.old 2>/dev/null; md5sum /boot/system/kernel_x86* | cut -c1-8; (nohup sh ~/tk/vchk.sh $N > /dev/null 2>&1 &); echo started" > $O
dead=0
for i in $(seq 1 160); do
	sleep 15
	if out=$(timeout 20 sh $V "cat ~/tk/vchk.out" 2>/dev/null); then
		dead=0; echo "$out" | grep -q DONE && { echo "$out" >> $O; break; }
	else
		dead=$((dead+1))
		if [ $dead -ge 4 ]; then
			echo "HANG $(date +%T); last progress:" >> $O; echo "$out" >> $O
			pve POST /nodes/pve/qemu/$VM/monitor --data-urlencode "command=info registers -a" | tr -d '"' | sed 's/\\r\\n/\n/g' | grep -E "^CPU|^[RE]IP" >> $O
			pve POST /nodes/pve/qemu/$VM/status/reset > /dev/null; sleep 60
			for j in $(seq 1 40); do timeout 20 sh $V true 2>/dev/null && break; sleep 3; done
			v "cat ~/tk/vchk.out; ls -la /var/log/previous_syslog; grep -a -v PageWriteWrapper /var/log/previous_syslog | tail -n 120" >> $O
			break
		fi
	fi
done
echo "HW-DONE $TAG" >> $O; tail -n 3 $O
