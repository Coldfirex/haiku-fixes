S=/c/Users/Alan/AppData/Local/Temp/claude/s/075058039172/scratchpad; cd $S/lapn; O=wrun.txt; : > $O; . $S/bfsidx/kdl109.sh
V() { timeout ${T:-60} sh $S/v109.sh "$1" 2>&1 | grep -v "post-quantum\|store now\|pq.html"; }
say() { echo "$(date +%T) $*" | tee -a $O; }
RS() { sh $S0/pve/pve.sh POST /nodes/pve/qemu/109/status/reset > /dev/null; }
# five small broadcast packets a second, so that some traffic arrives in the window
perl -e 'use Socket; socket(S,PF_INET,SOCK_DGRAM,17); setsockopt(S,SOL_SOCKET,SO_BROADCAST,1); $a=sockaddr_in(40009,inet_aton("192.168.250.255")); $e=time+7200; while(time<$e){send(S,"test",0,$a); select(undef,undef,undef,0.2)}' & BP=$!; trap "kill $BP 2>/dev/null" EXIT
for k in "wstock 10" "wfix 20"; do set -- $k; ok=0; bad=0; cap=0
	V "pkgman install -y ~/nfix/haiku-$1.hpkg 2>&1 | tail -n 1; md5sum ~/nfix/out/stack.$1 | cut -c1-8; sync; sync" | tee -a $O
	for i in $(seq 1 $2); do RS; t0=$(date +%s); up=0; sleep 20
		while [ $(($(date +%s)-t0)) -lt 100 ]; do m=$(T=12 V 'md5sum /boot/system/add-ons/kernel/network/stack | cut -c1-8; grep -a -c WIDEN /var/log/syslog; sync' | tr '\n' ' '); echo "$m" | grep -q "^[0-9a-f]\{8\} " && { up=1; break; }; sleep 2; done
		if [ $up = 1 ]; then ok=$((ok+1)); say "$1 boot $i: up after $(($(date +%s)-t0))s, stack $m"
		else bad=$((bad+1)); say "$1 boot $i: NO NETWORK after 100s"
			if [ $cap = 0 ]; then cap=1; HOST "echo 'screendump /var/tmp/nvmm109.ppm' | qm monitor 109 > /dev/null 2>&1; sleep 1; gzip -c /var/tmp/nvmm109.ppm; rm -f /var/tmp/nvmm109.ppm" | gzip -d > scr-$1.ppm
				key alt-sysrq-d; sleep 5; line "paging off"; line "waiting"; sleep 2; kread 66060288 500000 | sed 's/\x1b\[[0-9;]*m//g' | tr -d '\r' > kw-$1.txt; HOST 'rm -f /var/tmp/nvmm109.mem'; say "$1: $(grep -a -c 'kdebug> waiting' kw-$1.txt) lists, lock waiters: $(grep -a 'rwlock\|mutex\|recursive\|rec_lock' kw-$1.txt | grep -a waiting | cut -c1-130 | tail -n 8 | tr '\n' ';')"; [ $1 = wfix ] && { say "wfix: left in the debugger"; exit 1; }; fi; fi
	done; say "$1: $ok with network, $bad without"; RS; sleep 22; for j in $(seq 1 30); do timeout 12 sh $S/v109.sh true 2>/dev/null && break; [ $((j % 6)) = 0 ] && { RS; sleep 22; }; sleep 3; done
done; say WRUN-DONE
