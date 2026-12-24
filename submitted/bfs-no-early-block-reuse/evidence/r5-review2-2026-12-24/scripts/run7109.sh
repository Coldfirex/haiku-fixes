#!/bin/sh
# run109r5.sh: #1718 review fixes, 32-bit on VM 109 (stock 3596
# x86_gcc2h). Own snapshot + serial log, worktree ~/r1718w32 (main
# e9177c259c, own generated dir), b5.sh builds r4d / r5d / r5; for each:
# test package, reboot, loaded md5s, unmloop.sh (a hang is recorded and
# the VM reset). Rollback at the end (also removes the serial args).
SP=<scratchpad>
cd $SP || exit 1
R=$SP/r1718r5/v1097; mkdir -p $R; L=$R/run.log; : > $L
CO=<coord>/t15585/COORDINATION.md
V="timeout 3000 sh $SP/headless/vm109.sh"; VI="sh $SP/headless/vm109i.sh"
SNAP=bfsreset-1718r7; W=/boot/home/r1718w32; SER=/tmp/bfsreset-ser109-r7.log
log() { echo "$(date +%H:%M:%S) $*" | tee -a $L; }
filt() { grep -v "WARNING\|post-quantum\|vulnerable\|upgraded"; }
pve() { ssh -i $HOME/.ssh/proxmox_root_ed25519 -o IdentitiesOnly=yes <user>@<lan> "$@"; }
waitup() { for w in $(seq 1 60); do sleep 10; o=$($V 'uptime; uname -m' 2>/dev/null) && [ -n "$o" ] && { log "up: $o"; return 0; }; done; log "no ssh in 10 min"; return 1; }
cleanup() {
	pve "cat $SER" > $R/serial.log 2>/dev/null; log "serial log kept: $(wc -l < $R/serial.log) lines"
	pve "qm stop 109 && qm rollback 109 $SNAP && qm delsnapshot 109 $SNAP && rm -f $SER && qm start 109; qm config 109 | grep -E '^(boot|args)'; qm listsnapshot 109" 2>&1 | grep -v WARNING | tee -a $L
	waitup; o=$($V 'md5sum /boot/system/kernel_x86 | cut -c1-8; md5sum ~/config/settings/ssh/authorized_keys | cut -c1-8' 2>/dev/null | tr '\n' ' ')
	log "after rollback: $o (want 0433ef4d 38d6f914)"
	echo "- $(date '+%Y-%m-%d %H:%M') bfs-reset: VM 109 RELEASED: #1718 review fixes 32-bit $1; rolled back to stock 3596 ($o), snapshot deleted, serial args gone." >> $CO
	log "=== done ($1)"
}
fail() { log "FAIL: $*"; cleanup "stopped early: $*"; exit 1; }
copyto() { tr -d '\r' < $1 | $VI "cat > $2" 2>/dev/null; [ "$(tr -d '\r' < $1 | md5sum | cut -c1-8)" = "$($V "md5sum < $2" 2>/dev/null | cut -c1-8)" ] || fail "copy $1"; }
for i in $(seq 1 240); do grep "VM 109 \(BOOKED\|RELEASED\)" $CO | tail -1 | grep -q RELEASED && break; sleep 30; done; sleep 20
grep "VM 109 \(BOOKED\|RELEASED\)" $CO | tail -1 | grep -q RELEASED || { log "VM 109 booked: $(grep 'VM 109 \(BOOKED\|RELEASED\)' $CO | tail -1 | cut -c1-90)"; exit 1; }
o=$($V "md5sum /boot/system/kernel_x86 | cut -c1-8; ps | grep -c '[j]am \|[s]tress-ng\|[g]cc '" 2>/dev/null | tr '\n' ' '); log "VM 109: $o"
[ "$o" = "0433ef4d 0 " ] || { log "not stock 3596 or busy"; exit 1; }
pve "qm listsnapshot 109" | grep -v "current\|pre-base-update" | grep -q "\->" && { log "other snapshot on 109"; exit 1; }
pve "qm config 109" | grep -q "^args" && { log "VM 109 has args"; exit 1; }
echo "- $(date '+%Y-%m-%d %H:%M') bfs-reset: VM 109 BOOKED ~2 h (asked alan-6b, perf-scaling, pr-watch): #1718 controls for the lost blocks (test-only kick builds: main, r5, r5+delay), own snapshot $SNAP + serial log, 3 test packages, unmount loop, rollback." >> $CO
log "=== snapshot (shut down), serial, start"
pve "qm shutdown 109 --timeout 180 && rm -f $SER && qm snapshot 109 $SNAP --description 'bfs-reset #1718 r5 32-bit; delete after' && qm set 109 --args '-chardev file,id=serbr,path=$SER,append=on -serial chardev:serbr' && qm start 109" 2>&1 | grep -v WARNING >> $L || { log "FAIL snapshot"; exit 1; }
waitup || fail "boot"
$V 'rm -rf ~/r5; mkdir -p ~/r5' 2>/dev/null
for f in r1718r5/b7.sh r1718r5/kick.diff r1718r5/mainkick.diff r1718r5/pr1718-r4.diff r1718r5/pr1718-r5.diff r1718r5/unmloop.sh pkinst32-3596.sh; do copyto $f "~/r5/$(basename $f)"; done
log "=== build"
$V "cd ~/j1448/src && { git cat-file -t e9177c259c >/dev/null || git fetch -q https://github.com/RenkuOS/Source.git main; }; git cat-file -t e9177c259c >/dev/null || exit 3; [ -d $W ] || git worktree add -q --detach $W e9177c259c || exit 4; mkdir -p $W/generated && cd $W/generated && { [ -f build/BuildConfig ] || ../configure > ~/r5/configure.log 2>&1 || exit 7; }; sh ~/r5/b7.sh $W ~/r5 x86" 2>&1 | filt | tee $R/build.txt >> $L
[ "$(grep -c "jam=0" $R/build.txt)" = 3 ] || fail "build"
grep -q "worktree reset: 0" $R/build.txt || log "WARNING: worktree not clean after build"
sfx=9470
for t in mk:10 r5k0:10 r5k:10; do
	v=${t%%:*}; n=${t#*:}; sfx=$((sfx + 1))
	log "=== $v ($n iterations)"
	$V "cd ~/r5 && cp $v/kernel_x86 $v/bfs . && chmod +x pkinst32-3596.sh && ./pkinst32-3596.sh ~/r5 $sfx kernel_x86=kernel_x86 add-ons/kernel/file_systems/bfs=bfs" 2>&1 | filt | tee $R/pk-$v.txt >> $L
	grep -q "not in package\|mismatch\|no stock\|rror\|cannot" $R/pk-$v.txt && fail "package $v"
	KM=$($V "md5sum < ~/r5/$v/kernel_x86 | cut -c1-8" 2>/dev/null); BM=$($V "md5sum < ~/r5/$v/bfs | cut -c1-8" 2>/dev/null)
	S0=$($V "wc -l < /var/log/syslog" 2>/dev/null | tr -d " ")
	$V 'sync; shutdown -r' >/dev/null 2>&1; sleep 30
	waitup || fail "boot $v"
	o=$($V 'md5sum /boot/system/kernel_x86 /boot/system/add-ons/kernel/file_systems/bfs | cut -c1-8 | tr "\n" " "' 2>/dev/null); log "loaded: $o (want $KM $BM)"
	[ "$o" = "$KM $BM " ] || fail "$v not loaded"
	$V "bash ~/r5/unmloop.sh /boot/home/unm/u.img $n /unm < /dev/null > /dev/null 2>&1; cat ~/unmloop.log" > $R/unm-$v.txt 2>&1
	log "$v: $(grep RESULT $R/unm-$v.txt || echo 'no RESULT line')"
	grep HANG $R/unm-$v.txt | tee -a $L
	$V "tail -n +$S0 /var/log/syslog | grep -a 'bfs-test\|fs_unmount\|PANIC\|ASSERT\|KERN: bfs' | tail -20" > $R/syslog-$v.txt 2>/dev/null
	log "$v: delay marker in syslog: $(grep -c "bfs-test: log write delay" $R/syslog-$v.txt), unmount kicks: $(grep -c "bfs-test: unmount kick" $R/syslog-$v.txt)"
	if grep -q HANG $R/unm-$v.txt; then
		$V 'cat ~/unmloop-hang-threads.txt' > $R/hang-threads-$v.txt 2>&1
		log "$v: hang threads saved ($(wc -l < $R/hang-threads-$v.txt) lines); resetting the VM"
		pve "qm reset 109" >> $L 2>&1; sleep 30
		waitup || fail "no boot after reset ($v)"
	fi
	$V 'cat /var/log/syslog' 2>/dev/null | filt > $R/syslog-full-$v.txt
done
cleanup "done"
