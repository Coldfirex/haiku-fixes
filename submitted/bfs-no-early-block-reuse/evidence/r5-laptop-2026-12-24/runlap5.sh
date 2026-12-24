#!/bin/sh
# runlap5.sh: #1718 r5 (review fixes) on real hardware (laptop, stock 3596): test package with
# kernel 07ef8c21 + bfs bba41b6e (VBox build of main e9177c259c + r5), reboot,
# USB-disk soak (checkfs after each run), enospc-mkfifo + enospc-attr 10
# rounds each, unmount loop 60 (unmloop.sh), then stock package, reboot, display mode + workspaces check.
SP=<scratchpad>
cd $SP || exit 1
R=$SP/r1718r5/lap/out; mkdir -p $R; L=$R/run.log; : > $L
CO=<coord>/t15585/COORDINATION.md
V="timeout 2400 sh $SP/headless/lap.sh"; VI="sh $SP/headless/lapi.sh"
K=$SP/ioer4/vb/kernel_x86_64; B=$SP/r1718r5/lap/bfs; KM=$(md5sum < $K | cut -c1-8); BM=$(md5sum < $B | cut -c1-8)
F="grep -v WARNING\|post-quantum\|vulnerable\|upgraded\|store.now\|pq.html"
log() { echo "$(date +%H:%M:%S) $*" | tee -a $L; }
waitup() { for w in $(seq 1 60); do sleep 10; o=$($V 'uptime' 2>/dev/null) && [ -n "$o" ] && { log "up: $o"; return 0; }; done; log "no ssh in 10 min"; return 1; }
copyto() { tr -d '\r' < $1 | $VI "cat > $2" 2>/dev/null; [ "$(tr -d '\r' < $1 | md5sum | cut -c1-8)" = "$($V "md5sum < $2" 2>/dev/null | cut -c1-8)" ] || { log "copy $1 failed"; return 1; }; }
copybin() { $VI "cat > $2" < $1 2>/dev/null; [ "$(md5sum < $1 | cut -c1-8)" = "$($V "md5sum < $2" 2>/dev/null | cut -c1-8)" ] || { log "copy $1 failed"; return 1; }; }
restore() {
	log "=== restore ($1)"
	$V 'cd ~/r5lap && ./pkinst3596.sh ~/r5lap stock' 2>&1 | $F | tee -a $L
	$V 'sync; shutdown -r' >/dev/null 2>&1; sleep 30
	if ! waitup; then
		echo "- $(date '+%Y-%m-%d %H:%M') bfs-reset: LAPTOP NOT BACK after the restore reboot (stock package installed): needs a look at the screen. Still booked by bfs-reset." >> $CO
		log "=== done (laptop not back after restore)"; exit 1
	fi
	sleep 25
	$V 'export DISPLAY=; ~/pw-screen/setmode1600at75' 2>&1 | $F | tail -2 >> $L
	o=$($V 'md5sum /boot/system/kernel_x86_64 | cut -c1-8; md5sum /boot/system/add-ons/kernel/file_systems/bfs | cut -c1-8; md5sum ~/config/settings/system/app_server/workspaces | cut -c1-8; md5sum ~/config/settings/ssh/authorized_keys | cut -c1-8; screenmode 2>/dev/null | head -1; ps | grep -c "[T]racker"; df | grep -c fstest' 2>/dev/null | tr '\n' ' ')
	log "after restore: $o (want kernel b661f318, workspaces ee0b2c7a, keys 38d6f914, 2560 1600 75 Hz, Tracker 1, fstest mounted 1)"
	$V 'screenshot -s ~/r5lap/after.png 2>&1; ls -l ~/r5lap/after.png' 2>&1 | $F >> $L
	$V 'cat ~/r5lap/after.png' > $R/after.png 2>/dev/null; log "screenshot: $(wc -c < $R/after.png) bytes"
	echo "- $(date '+%Y-%m-%d %H:%M') bfs-reset: LAPTOP RELEASED: #1718 r5 real-hardware test $1; stock 3596 back, checked: $o (screenshot saved)." >> $CO
	log "=== done ($1)"
}
log "=== checks (kernel $KM bfs $BM)"
[ "$KM $BM" = "07ef8c21 bba41b6e" ] || { log "local binaries wrong"; exit 1; }
for i in $(seq 1 3600); do grep "LAPTOP \(BOOKED\|RELEASED\)" $CO | tail -1 | grep -q RELEASED && break; sleep 2; done
sleep 20
o=$($V 'md5sum /boot/system/kernel_x86_64 | cut -c1-8; md5sum /boot/system/packages/haiku-r1~beta6_hrev60072_3596-1-x86_64.hpkg | cut -c1-8; ps | grep -c "[j]am \|[s]tress-ng\|[g]cc "' 2>/dev/null | tr '\n' ' ')
log "laptop: $o"; echo "$o" | grep -q "^b661f318 a5f9b537 0" || { log "not stock 3596 or busy"; exit 1; }
grep "LAPTOP \(BOOKED\|RELEASED\)" $CO | tail -1 | grep -q "RELEASED" || { log "laptop is booked"; exit 1; }
echo "- $(date '+%Y-%m-%d %H:%M') bfs-reset: LAPTOP BOOKED ~70 min (asked alan-6b, perf-scaling, pr-watch): #1718 r5 real hardware: kernel $KM + bfs $BM on 3596, reboot, USB-disk soak + enospc rounds, stock back + reboot, display/workspaces/Tracker checked." >> $CO
$V 'rm -rf ~/r5lap; mkdir -p ~/r5lap' 2>/dev/null
ok=1
for f in pkinst3596.sh r1718lap/soak.sh enospc-mkfifo.sh i1448/enospc-attr.sh r1718r5/unmloop.sh; do copyto $f "~/r5lap/$(basename $f)" || ok=0; done
copybin $K "~/r5lap/kernel_x86_64" || ok=0; copybin $B "~/r5lap/bfs" || ok=0
[ $ok = 1 ] || { log "FAIL copies"; echo "- $(date '+%Y-%m-%d %H:%M') bfs-reset: LAPTOP RELEASED: copies failed, nothing changed." >> $CO; exit 1; }
$V 'cd ~/r5lap && chmod +x pkinst3596.sh && ./pkinst3596.sh ~/r5lap 9455 kernel_x86_64=kernel_x86_64 add-ons/kernel/file_systems/bfs=bfs' 2>&1 | $F | tee $R/pk.txt >> $L
grep -q "not in package\|mismatch\|no stock\|rror\|cannot" $R/pk.txt && { restore "stopped early: package"; exit 1; }
$V 'sync; shutdown -r' >/dev/null 2>&1; sleep 30
if ! waitup; then
	echo "- $(date '+%Y-%m-%d %H:%M') bfs-reset: LAPTOP NOT BACK after booting the #1718 r5 test package: needs a look at the screen. Still booked by bfs-reset." >> $CO
	log "=== done (test package did not come up)"; exit 1
fi
o=$($V 'md5sum /boot/system/kernel_x86_64 /boot/system/add-ons/kernel/file_systems/bfs | cut -c1-8 | tr "\n" " "' 2>/dev/null); log "loaded: $o (want $KM $BM)"
[ "$o" = "$KM $BM " ] || { restore "stopped early: wrong kernel/bfs loaded"; exit 1; }
sleep 20
for t in "soak:sh ~/r5lap/soak.sh" "enospc-mkfifo:mkdir -p ~/enospc; bash ~/r5lap/enospc-mkfifo.sh /boot/home/enospc/e.img 10; cat ~/enospc-mkfifo.log" "enospc-attr:bash ~/r5lap/enospc-attr.sh /boot/home/enospc/e.img 10; cat ~/enospc.log" "unmloop:bash ~/r5lap/unmloop.sh /boot/home/unm/u.img 60 /unm < /dev/null > /dev/null 2>&1; cat ~/unmloop.log"; do
	n=${t%%:*}; log "$n start"
	$V "${t#*:}" > $R/$n.txt 2>&1; rc=$?
	case $n in
	soak) log "soak: ssh rc $rc, $(grep -ac 'successful run' $R/soak.txt)/10 completed, checkfs rc 0: $(grep -ac 'checkfs rc 0' $R/soak.txt)/10, not alloc/already set non-zero: $(grep -a 'blocks not allocated\|blocks already set\|could be freed' $R/soak.txt | grep -avc '^ *0 '), $(grep -a 'NOT THE\|CANNOT\|FAILED\|BUSY\|unmount rc\|SOAK-END' $R/soak.txt | tr '\n' ' ')";;
	unmloop) log "unmloop: ssh rc $rc, $(grep -a RESULT $R/unmloop.txt)";;
	*) log "$n: ssh rc $rc, rounds $(grep -ac '^round' $R/$n.txt), checkfs exit 0: $(grep -ac 'checkfs exit 0' $R/$n.txt)";;
	esac
	$V true 2>/dev/null || { sleep 30; $V true 2>/dev/null; } || { echo "- $(date '+%Y-%m-%d %H:%M') bfs-reset: LAPTOP NOT ANSWERING during $n with the #1718 r5 test package: needs a look at the screen (KDL?). Still booked." >> $CO; log "=== done (laptop stopped answering in $n)"; exit 1; }
done
$V 'grep -aci "PANIC\|ASSERT" /var/log/syslog; grep -a "bfs" /var/log/syslog | grep -aic "error\|corrupt\|invalid"' > $R/syslog-count.txt 2>&1; log "syslog panic/assert, bfs error lines: $($F < $R/syslog-count.txt | tr '\n' ' ')"
$V 'cat /var/log/syslog' 2>/dev/null | $F > $R/syslog.txt
restore "done"
