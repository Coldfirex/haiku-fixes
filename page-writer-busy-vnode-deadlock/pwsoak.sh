# pwsoak.sh: image soak with perf-scaling's page writer patches, then the same without them; debugger output on a hang
S=/c/Users/Alan/AppData/Local/Temp/claude/s/075058039172/scratchpad; cd $S/lapn; O=pwsoak.txt; : > $O; . $S/bfsidx/kdl109.sh
V() { timeout ${T:-60} sh $S/v109.sh "$1" 2>&1 | grep -v "post-quantum\|store now\|pq.html"; }; say() { echo "$(date +%T) $*" | tee -a $O; }
R() { for a in 1 2 3; do sh $S0/pve/pve.sh POST /nodes/pve/qemu/109/status/reset > /dev/null; sleep 22; for j in $(seq 1 15); do timeout 12 sh $S/v109.sh true 2>/dev/null && return 0; sleep 3; done; done; say "VM DOES NOT COME UP"; exit 1; }
for i in $(seq 1 120); do V 'cat ~/nfix/pw.out' > pwbuild.txt; grep -q "PWEND\|APPLYFAILED" pwbuild.txt && break; sleep 20; done; cat pwbuild.txt | tee -a $O
grep -q "kernel rc 0" pwbuild.txt && grep -q "pkg rc 0" pwbuild.txt && grep -q PWEND pwbuild.txt || { say "BUILD FAILED"; exit 1; }
pwsum=$(grep "kernel_x86.pw" pwbuild.txt | cut -c1-8); [ -n "$pwsum" ] && [ "$pwsum" != a08ec21d ] || { say "kernel not changed"; exit 1; }
cat imgsoak.sh | V 'cat > ~/nfix/t/imgsoak.sh; sync'
soak() { V "pkgman install -y ~/nfix/haiku-$1.hpkg 2>&1 | tail -n 1; sync; sync" > /dev/null; R; k=$(V 'md5sum /boot/system/kernel_x86' | cut -c1-8); [ "$k" = $2 ] || { say "$1: wrong kernel $k"; exit 1; }; say "$1: kernel $k active"
	V 'rm -f ~/nfix/t/soak.out; (nohup sh ~/nfix/t/imgsoak.sh 180 > ~/nfix/t/soak.out 2>&1 &); echo started'; rm -f soak-$1.txt; last=$(date +%s); n0=0
	while [ $(($(date +%s)-last)) -lt 600 ]; do sleep 20; V 'cat ~/nfix/t/soak.out; echo; echo "busy lines $(grep -a -c "is busy" /var/log/syslog)"' > soak.tmp; grep -q "busy lines" soak.tmp || continue; n=$(grep -v "busy lines" soak.tmp | wc -c); [ $n -gt 10 ] && [ $n != $n0 ] && { n0=$n; last=$(date +%s); cp soak.tmp soak-$1.txt; }; grep -q "SOAKEND\|FAILED\|REFUSED" soak-$1.txt 2>/dev/null && break; done
	cut -c1-260 soak-$1.txt | tee -a $O; grep -q SOAKEND soak-$1.txt && { say "$1: soak finished"; return; }; grep -q "FAILED\|REFUSED" soak-$1.txt && { say "$1: stopped with an error"; return; }
	say "$1: NO PROGRESS for 10 minutes"; key alt-sysrq-d; sleep 5; line "paging off"; line "waiting"; sleep 2; line "running"; w=$(grep -o "" /dev/null); line "threads 1"; sleep 2
	kread 66060288 1500000 | sed 's/\x1b\[[0-9;]*m//g' | tr -d '\r' > kpw-$1.txt; for t in $(grep -a "page writer\|vnode undertaker" kpw-$1.txt | awk '$2 ~ /^[0-9]+$/ {print $2}' | sort -un | head -8); do line "bt $t"; done
	for m in $(grep -a "mutex  " kpw-$1.txt | grep -a -o "mutex *0x[0-9a-f]*" | awk '{print $2}' | sort -u | head -5); do line "mutex $m"; done; sleep 2
	kread 66060288 1500000 | sed 's/\x1b\[[0-9;]*m//g' | tr -d '\r' > kpw-$1.txt; HOST 'rm -f /var/tmp/nvmm109.mem'; grep -a "mutex\|rwlock\|pguq\|holder:" kpw-$1.txt | grep -a "waiting \|holder" | cut -c1-130 | tail -n 25 | tee -a $O; }
soak pw $pwsum; soak fix a08ec21d; say PWSOAK-DONE
