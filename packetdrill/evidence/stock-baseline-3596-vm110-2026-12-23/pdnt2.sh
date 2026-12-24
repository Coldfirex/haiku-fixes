#!/bin/sh
SP=<path>
cd $SP || exit 1
R=$SP/rpdnt2; mkdir -p $R
L=$R/run.log
VX=$SP/headless/vm110x.sh
PV=<path>
SNAP=bfsreset-pdnt
SER=/tmp/bfsreset-ser110-nt.log
log() { echo "$(date +%H:%M:%S) $*" | tee -a $L; }
pve() { ssh -i $HOME/.ssh/proxmox_root_ed25519 -o IdentitiesOnly=yes root@<lan> "$@"; }
v101sudo() { tr -d '\r' < $PV/vm101.txt | grep -i "^password=" | cut -d= -f2- | T=120 bash $PV/v101.sh "sudo -S -p '' bash -c \"$1\""; }
macok() {
	pve "ping -c 1 -W 2 <lan> >/dev/null; ip neigh show <lan>" | tee -a $L | grep -qi "bc:24:11:dc:46:70"
}
waitup() {
	for w in $(seq 1 60); do
		sleep 10
		o=$($VX 'uptime; uname -m' 2>/dev/null) && [ -n "$o" ] && { log "up: $o"; macok || { log "MAC mismatch at .165"; return 1; }; return 0; }
	done
	log "VM did not come back in 10 min"; return 1
}
ser() { pve "cat $SER"; }
kdl() { # kdl "<command>": type it, wait, print the new serial lines
	n=$(ser | wc -l)
	sh $SP/kdltype.sh 110 "$1"
	sleep ${2:-3}
	ser | tail -n +$((n+1)) | tee -a $R/kdl.txt
}
cleanup() {
	log "=== cleanup"
	ser > $R/serial.log 2>/dev/null; log "serial log $(wc -l < $R/serial.log) lines"
	pve "qm stop 110; qm rollback 110 $SNAP && qm delsnapshot 110 $SNAP && rm -f $SER; qm config 110 | grep -E '^(boot|args)'; qm status 110; qm listsnapshot 110" 2>&1 | tee -a $L
	v101sudo "pkill -x packetdrill; tail -5 /home/<user>/pd/server.log" 2>&1 | tee -a $L
	pve "qm shutdown 101 --timeout 120; qm status 101" 2>&1 | tee -a $L
	log "=== done"
}
CO=<path>
fail() { log "FAIL: $*"; cleanup; echo "- $(date "+%Y-%m-%d %H:%M") bfs-reset: VM 110 RELEASED and VM 101 RELEASED: packetdrill net-timer A/B stopped early ($*); VM 110 rolled back, snapshot deleted, stopped; VM 101 shut down." >> $CO; exit 1; }
NP=/boot/system/non-packaged/add-ons/kernel/network/stack
: > $L; : > $R/results.txt
log "=== checks"
for m in base fix; do log "module $m: $(md5sum < pdnt/stack-$m-3596-x86_64 | cut -c1-32)"; done
[ "$(md5sum < pdnt/stack-base-3596-x86_64 | cut -c1-8)" = 6e23531b ] && [ "$(md5sum < pdnt/stack-fix-3596-x86_64 | cut -c1-8)" = eef9b799 ] || { log "module md5 wrong"; exit 1; }
pve "qm status 110; qm status 101; qm listsnapshot 110; qm config 110 | grep -E '^(boot|args)'" 2>&1 | tee -a $L
pve "qm status 110" | grep -q stopped || { log "VM 110 not stopped"; exit 1; }
pve "qm listsnapshot 110" | grep -v current | grep -q "\->" && { log "other snapshot on 110"; exit 1; }
pve "qm config 110" | grep -q "^args" && { log "VM 110 has args"; exit 1; }
for m in "VM 110" "VM 101"; do last=$(grep "$m \\(BOOKED\\|RELEASED\\)" $CO | tail -1); echo "$last" | grep -q "$m BOOKED" && { log "$m is booked: $(echo "$last" | cut -c1-90)"; exit 1; }; done
echo "- $(date '+%Y-%m-%d %H:%M') bfs-reset: VM 110 BOOKED and VM 101 BOOKED about 45 min (rerun, wire server check added; within the slot OK'd by peers): packetdrill remote A/B of perf-scaling's net-timer stack module (stock 6e23531b vs fix eef9b799, non-packaged), own snapshot $SNAP, VM 110 rolled back + stopped and VM 101 shut down after." >> $CO
log "=== VM 101 wire server"
pve "qm status 101 | grep -q running || qm start 101" 2>&1 | tee -a $L
for w in $(seq 1 30); do T=15 bash $PV/v101.sh true 2>/dev/null && break; sleep 10; done
v101sudo "pkill -x packetdrill; cd /home/<user>/pd/packetdrill/gtests/net/packetdrill && (nohup ./packetdrill --wire_server --wire_server_dev=ens18 > /home/<user>/pd/server.log 2>&1 < /dev/null &) ; sleep 2; pgrep -ax packetdrill" 2>&1 | tee -a $L
grep -q "wire_server" $L || fail "wire server not running"
v101sudo "false" >/dev/null 2>&1 && fail "v101sudo does not pass the exit status"; v101sudo "ss -ltn | grep -q :8081" >/dev/null 2>&1 || fail "wire server not listening on 8081 after start"; log "wire server listening on 8081"
log "=== VM 110 snapshot, serial, boot ide0 (x86_64)"
pve "rm -f $SER; qm snapshot 110 $SNAP --description 'bfs-reset packetdrill net-timer A/B; delete after' && qm set 110 --args '-chardev file,id=serbr,path=$SER,append=on -serial chardev:serbr' && qm set 110 --boot order=ide0 && qm start 110" 2>&1 | tee -a $L || fail "snapshot/start"
waitup || fail "boot"
log "=== client build (nplab be0a3b9 + hf port diff, libpcap_devel copied in)"
for f in pdsrc.tgz libpcap_devel.hpkg pdnt/stack-base-3596-x86_64 pdnt/stack-fix-3596-x86_64; do
	b=$(basename $f); sh $SP/headless/vm110xi.sh "mkdir -p ~/pd; cat > ~/pd/$b" < $SP/$f
	[ "$($VX "md5sum < ~/pd/$b" | cut -c1-8)" = "$(md5sum < $SP/$f | cut -c1-8)" ] || fail "copy $f"
done
timeout 600 $VX 'yes | pkgman install ~/pd/libpcap_devel.hpkg 2>&1 | tail -1; rm -rf ~/pd/packetdrill; mkdir -p ~/pd/packetdrill && cd ~/pd/packetdrill && tar xzf ../pdsrc.tgz && cd gtests/net/packetdrill && make -f Makefile.Haiku -j2 > ~/pd/build.log 2>&1; echo make=$?; md5sum /boot/system/kernel_x86_64 | cut -c1-8; uname -v; ls -l ~/pd/packetdrill/gtests/net/packetdrill/packetdrill' 2>&1 | tee -a $L
grep -q "make=0" $L || { $VX 'tail -15 ~/pd/build.log' >> $L 2>&1; fail "build"; }
grep -q "^b661f318" $L || fail "kernel not stock 3596"
A="--wire_client --wire_server_ip=<lan> --wire_client_dev=/dev/net/virtio/0 --local_ip=10.99.0.2 --gateway_ip=10.99.0.1 --netmask_ip=255.255.255.0 --remote_ip=192.0.2.1"
PORT=8600
wsup() { # make sure the wire server listens on 8081; restart it if not
	for k in 1 2 3; do
		v101sudo "ss -ltn | grep -q :8081" >/dev/null 2>&1 && return 0
		log "wire server not listening (try $k): restarting"
		v101sudo "pkill -9 -x packetdrill; sleep 2; cd /home/<user>/pd/packetdrill/gtests/net/packetdrill && (setsid nohup ./packetdrill --wire_server --wire_server_dev=ens18 >> /home/<user>/pd/server.log 2>&1 < /dev/null &); sleep 3" >/dev/null 2>&1
	done
	v101sudo "ss -ltn | grep -q :8081" >/dev/null 2>&1 || fail "wire server will not start"
}
runone() { # runone <label> <test>; --no_cleanup and a fresh --bind_port each run
	PORT=$((PORT+1))
	wsup
	timeout 120 $VX "cd ~/pd/packetdrill/gtests/net/packetdrill && (./packetdrill $A --bind_port=$PORT --no_cleanup $2 > ~/pd/h.txt 2>&1; echo rc=\$? >> ~/pd/h.txt) > /dev/null 2>&1 < /dev/null & sleep 45; if ps | grep -q '[p]acketdrill --wire'; then echo HUNG; for t in \$(ps | grep '[p]acketdrill --wire' | awk '{print \$(NF-3)}'); do kill -9 \$t; done; sleep 2; ps | grep -c '[p]acketdrill --wire'; else tr '\n' ' ' < ~/pd/h.txt | cut -c1-300; fi" > $R/one.txt 2>&1
	if grep -q HUNG $R/one.txt; then r="HUNG (left after kill: $(tail -1 $R/one.txt))"; else r=$(tail -1 $R/one.txt); fi
	echo "$1 $2 $r" >> $R/results.txt; log "$1 $(basename $2): $(echo "$r" | cut -c1-160)"
	case "$r" in *HUNG*) v101sudo "pkill -9 -x packetdrill" >/dev/null 2>&1; sleep 2;; esac
}
TESTS=$($VX 'cd ~/pd/packetdrill/gtests/net/packetdrill && find tests/bsd/tcp tests/bsd/udp -name "*.pkt" | sort' 2>/dev/null | grep "\.pkt$")
log "tests: $(echo "$TESTS" | wc -l)"
for m in base fix; do
	log "=== round $m: module into non-packaged, reboot"
	$VX "mkdir -p $(dirname $NP) && cp ~/pd/stack-$m-3596-x86_64 $NP && sync && md5sum $NP | cut -c1-8" 2>&1 | tee -a $L
	$VX 'sync; shutdown -r' >/dev/null 2>&1; sleep 30
	waitup || fail "boot with the $m module"
	o=$($VX "listimage 1 | grep -a 'network/stack'; md5sum $NP | cut -c1-8" 2>/dev/null); echo "$o" >> $L
	echo "$o" | grep -q "non-packaged/add-ons/kernel/network/stack" || fail "$m module not loaded from non-packaged"
	[ "$(echo "$o" | grep -c 'network/stack')" = 1 ] || fail "more than one stack image loaded"
	log "loaded: $(echo "$o" | tr '\n' ' ' | tr -s ' ' | cut -c1-200)"
	for t in $TESTS; do runone $m $t; done
	$VX 'grep -aci "PANIC\|ASSERT" /var/log/syslog' > $R/panic-$m.txt 2>&1
	log "round $m: rc=0 $(grep "^$m " $R/results.txt | grep -c 'rc=0'), hung $(grep "^$m " $R/results.txt | grep -c HUNG), of $(grep -c "^$m " $R/results.txt); syslog PANIC/ASSERT: $(tail -1 $R/panic-$m.txt)"
done
$VX "rm -f $NP; sync; ls $NP 2>&1 | tail -1" 2>&1 | tee -a $L
log "=== per-script diff (base vs fix)"
for t in $TESTS; do b=$(grep "^base $t " $R/results.txt | sed 's/.*rc=\([0-9]*\).*/rc=\1/; s/.*HUNG.*/HUNG/'); f=$(grep "^fix $t " $R/results.txt | sed 's/.*rc=\([0-9]*\).*/rc=\1/; s/.*HUNG.*/HUNG/'); echo "$t base:$b fix:$f $([ "$b" = "$f" ] && echo same || echo DIFFERENT)"; done | tee $R/diff.txt >> $L
cleanup
echo "- $(date '+%Y-%m-%d %H:%M') bfs-reset: VM 110 RELEASED and VM 101 RELEASED: packetdrill net-timer A/B done; VM 110 rolled back, snapshot deleted, stopped; VM 101 shut down." >> $CO
