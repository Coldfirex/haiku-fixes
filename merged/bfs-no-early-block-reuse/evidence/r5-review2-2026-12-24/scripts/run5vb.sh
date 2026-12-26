#!/bin/sh
# run5vb.sh: #1718 review fixes on VBox (x86_64, stock 3596). b5.sh builds
# r4d / r5d / r5 (main e9177c259c + diff, own generated dir in ~/r1801w);
# host snapshot; for each variant: test package (3596 + kernel + bfs),
# reboot, loaded md5s checked, unmloop.sh; a hang is recorded and the VM
# reset. Restores the snapshot at the end.
SP=<scratchpad>
cd $SP || exit 1
R=$SP/r1718r5/vb; mkdir -p $R; L=$R/run.log; : > $L
CO=<coord>/t15585/COORDINATION.md
VX="timeout 2400 sh $SP/headless/vbox.sh"; VXI="sh $SP/headless/vboxi.sh"
H="ssh -i $HOME/.ssh/claude_vbox_ed25519 -o IdentitiesOnly=yes -o BatchMode=yes -o ConnectTimeout=10 <user>@<lan>"
VM='"C:\Program Files\Oracle\VirtualBox\VBoxManage.exe"'
SNAP=bfsreset-1718r5; snapped=0
log() { echo "$(date +%H:%M:%S) $*" | tee -a $L; }
filt() { grep -v "WARNING\|post-quantum\|vulnerable\|upgraded"; }
waitup() { for w in $(seq 1 42); do sleep 10; o=$($VX 'uptime; uname -m' 2>/dev/null) && [ -n "$o" ] && { log "up: $o"; return 0; }; done; log "no ssh in 7 min"; return 1; }
shot() { $H "$VM controlvm RenkuOS-64 screenshotpng <vbox-host-home>/AppData/Local/Temp/bfsreset-$1.png" >> $L 2>&1; $H "type <vbox-host-home>\\AppData\\Local\\Temp\\bfsreset-$1.png" > $R/screen-$1.png 2>/dev/null; log "screenshot $1: $(wc -c < $R/screen-$1.png) bytes"; }
cleanup() {
	if [ $snapped = 1 ]; then
		$H "$VM controlvm RenkuOS-64 poweroff" >> $L 2>&1; sleep 5
		$H "$VM snapshot RenkuOS-64 restore $SNAP && $VM snapshot RenkuOS-64 delete $SNAP && $VM startvm RenkuOS-64 --type headless" >> $L 2>&1
		waitup
	fi
	o=$($VX 'md5sum /boot/system/kernel_x86_64 /boot/system/add-ons/kernel/file_systems/bfs ~/.ssh/authorized_keys 2>/dev/null | cut -c1-8 | tr "\n" " "' 2>/dev/null)
	log "after restore: $o (want b661f318 a775cff0 $AK)"
	s=$($H "$VM snapshot RenkuOS-64 list" 2>&1 | tr -d '\r' | head -1)
	log "snapshots: $s"
	echo "- $(date '+%Y-%m-%d %H:%M') bfs-reset: VBOX RELEASED: #1718 review-fix tests $1; snapshot restored and deleted ($o)." >> $CO
	log "=== done ($1)"
}
fail() { log "FAIL: $*"; cleanup "stopped early: $*"; exit 1; }
copyto() { tr -d '\r' < $1 | $VXI "cat > $2" 2>/dev/null; [ "$(tr -d '\r' < $1 | md5sum | cut -c1-8)" = "$($VX "md5sum < $2" 2>/dev/null | cut -c1-8)" ] || fail "copy $1"; }
log "=== checks"
o=$($VX 'md5sum /boot/system/kernel_x86_64 /boot/system/add-ons/kernel/file_systems/bfs | cut -c1-8 | tr "\n" " "; ps | grep -c "[j]am \|[s]tress-ng\|[g]cc "' 2>/dev/null | tr '\n' ' '); log "VBox: $o"
case "$o" in "b661f318 a775cff0 0"*) ;; *) log "VBox not stock 3596 or busy"; exit 1;; esac
AK=$($VX 'md5sum < ~/.ssh/authorized_keys | cut -c1-8' 2>/dev/null); log "authorized_keys $AK"
$H "$VM snapshot RenkuOS-64 list" 2>&1 | grep -q "does not have any snapshots" || { log "VBox has snapshots already"; exit 1; }
grep "VBOX \(BOOKED\|RELEASED\)" $CO | tail -1 | grep -q RELEASED || { log "VBox booked: $(grep 'VBOX \(BOOKED\|RELEASED\)' $CO | tail -1 | cut -c1-80)"; exit 1; }
echo "- $(date '+%Y-%m-%d %H:%M') bfs-reset: VBOX BOOKED ~2 h (asked alan-6b, perf-scaling, pr-watch): #1718 review fixes: builds in ~/r1801w, host snapshot $SNAP, 3 test packages, unmount loop, restore." >> $CO
$VX 'rm -rf ~/r5; mkdir -p ~/r5' 2>/dev/null
for f in r1718r5/b5.sh r1718r5/pr1718-r4.diff r1718r5/pr1718-r5.diff r1718r5/unmloop.sh pkinst3596.sh; do copyto $f "~/r5/$(basename $f)"; done
log "=== build"
$VX 'cd ~/Desktop/sources/haiku && git cat-file -t e9177c259c >/dev/null && sh ~/r5/b5.sh ~/r1801w ~/r5 x86_64' 2>&1 | filt | tee $R/build.txt >> $L
[ "$(grep -c 'jam=0' $R/build.txt)" = 3 ] || fail "build"
grep -q "worktree reset: 0" $R/build.txt || log "WARNING: worktree not clean after build"
$H "$VM snapshot RenkuOS-64 take $SNAP --live" >> $L 2>&1 || fail "snapshot"; snapped=1
sfx=9450
for t in r4d:40 r5d:60 r5:120; do
	v=${t%%:*}; n=${t#*:}; sfx=$((sfx + 1))
	log "=== $v ($n iterations)"
	$VX "cd ~/r5 && cp $v/kernel_x86_64 $v/bfs . && chmod +x pkinst3596.sh && ./pkinst3596.sh ~/r5 $sfx kernel_x86_64=kernel_x86_64 add-ons/kernel/file_systems/bfs=bfs" 2>&1 | filt | tee $R/pk-$v.txt >> $L
	grep -q "not in package\|mismatch\|no stock\|rror\|cannot" $R/pk-$v.txt && fail "package $v"
	KM=$($VX "md5sum < ~/r5/$v/kernel_x86_64 | cut -c1-8" 2>/dev/null); BM=$($VX "md5sum < ~/r5/$v/bfs | cut -c1-8" 2>/dev/null)
	S0=$($VX "wc -l < /var/log/syslog" 2>/dev/null | tr -d " ")
	$VX 'sync; shutdown -r' >/dev/null 2>&1; sleep 30
	waitup || { shot boot-$v; log "$v: no boot after shutdown -r: resetting"; $H "$VM controlvm RenkuOS-64 reset" >> $L 2>&1; sleep 20; waitup || { shot boot2-$v; fail "boot $v"; }; }
	o=$($VX 'md5sum /boot/system/kernel_x86_64 /boot/system/add-ons/kernel/file_systems/bfs | cut -c1-8 | tr "\n" " "' 2>/dev/null); log "loaded: $o (want $KM $BM)"
	[ "$o" = "$KM $BM " ] || fail "$v not loaded"
	$VX "bash ~/r5/unmloop.sh /boot/home/unm/u.img $n /unm < /dev/null > /dev/null 2>&1; cat ~/unmloop.log" > $R/unm-$v.txt 2>&1
	log "$v: $(grep RESULT $R/unm-$v.txt || echo 'no RESULT line')"
	grep HANG $R/unm-$v.txt | tee -a $L
	$VX "tail -n +$S0 /var/log/syslog | grep -a 'bfs-test\|PANIC\|ASSERT\|KERN: bfs' | tail -20" > $R/syslog-$v.txt 2>/dev/null
	log "$v: delay marker in syslog: $(grep -c 'bfs-test: log write delay' $R/syslog-$v.txt)"
	if grep -q HANG $R/unm-$v.txt; then
		$VX 'cat ~/unmloop-hang-threads.txt' > $R/hang-threads-$v.txt 2>&1
		log "$v: hang threads saved ($(wc -l < $R/hang-threads-$v.txt) lines); resetting the VM"
		$H "$VM controlvm RenkuOS-64 reset" >> $L 2>&1; sleep 20
		waitup || { shot reset-$v; fail "no boot after reset ($v)"; }
	fi
	$VX 'cat /var/log/syslog' 2>/dev/null | filt > $R/syslog-full-$v.txt
done
cleanup "done"
