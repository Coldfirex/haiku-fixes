#!/bin/bash
# ksoak.sh <108|109> [secs]: BFS soak. Snapshot; every stress-ng filesystem
# stressor on stock bfs (the boot volume); install the fixed bfs (repacked
# haiku package rev 132), cold start; the same stressors, a concurrent mix,
# then hard resets during writes (journal replay at boot) with checkfs after
# each. After a hang: screenshot, cold start, go on. Roll back + delete.
ID=$1; SECS=${2:-30}; [ "$ID" = 108 ] && { H8=vm8.sh; ARCH=x86_64; } || { H8=v109.sh; ARCH=x86_gcc2; }
S0=/c/Users/Alan/AppData/Local/Temp/claude/ca7dd5780012f1f0/6fd6e46e-2c50-4c23-87e4-b7a3508b9f30/scratchpad
S=/c/Users/Alan/AppData/Local/Temp/claude/s/075058039172/scratchpad
H=/c/Users/Alan/AppData/Local/Temp/claude/s/488868204755/scratchpad/headless
OUT=$S/bfsk/soak-$ID; mkdir -p $OUT
PVE="sh $S0/pve/pve.sh"
VM="timeout 60 sh $S/$H8"
SNAP=bfsfz-claude
log() { echo "[$(date +%H:%M:%S)] $*" | tee -a $OUT/log; }
clean() { grep -v "post-quantum\|store now\|pq.html"; }
waittask() {
	local upid; upid=$(echo "$1" | grep -o 'UPID:[^"]*'); [ -z "$upid" ] && return 1
	local enc; enc=$(printf %s "$upid" | sed 's/:/%3A/g')
	for i in $(seq 1 120); do r=$($PVE GET /nodes/pve/tasks/$enc/status)
		echo "$r" | grep -q '"status":"stopped"' && { echo "$r" | grep -q '"exitstatus":"OK"'; return; }; sleep 2; done; return 1
}
waitssh() { for i in $(seq 1 $1); do $VM true 2>/dev/null && return 0; sleep 2; done; return 1; }
shot() { for t in 1 2 3 4 5; do sh $H/snapvm.sh $ID $OUT/$1.jpg >/dev/null 2>&1 && { log "screenshot $1"; return; }; sleep 3; done; log "screenshot $1 FAILED"; }
finish() {
	$PVE POST /nodes/pve/qemu/$ID/status/stop >/dev/null; sleep 10
	r=$($PVE POST /nodes/pve/qemu/$ID/snapshot/$SNAP/rollback); waittask "$r" && log "rolled back" || log "ROLLBACK FAILED"
	r=$($PVE DELETE /nodes/pve/qemu/$ID/snapshot/$SNAP); waittask "$r" && log "snapshot deleted" || log "SNAPSHOT DELETE FAILED"
	r=$($PVE POST /nodes/pve/qemu/$ID/status/start); waittask "$r"; sleep 30; waitssh 40 && log "up on stock"
	$VM 'rm -rf ~/bfsk; ls -d ~/bfsk 2>&1; md5sum /boot/system/add-ons/kernel/file_systems/bfs; uptime' 2>&1 | clean | tee -a $OUT/log
	log "=== done"; exit 0
}
$VM 'sync; sync' 2>/dev/null
cold() {
	$PVE POST /nodes/pve/qemu/$ID/status/stop >/dev/null; sleep 10
	$PVE PUT /nodes/pve/qemu/$ID/config -d vga=std >/dev/null && log "vga=std set"
	r=$($PVE POST /nodes/pve/qemu/$ID/status/start); waittask "$r"; sleep 30
	waitssh 60 && log "up (cold start, vga=std)" || { log "NO BOOT"; shot noboot; finish; }
}
STRESSORS="access chdir chmod chown copy-file dentry dir dirdeep dirmany dup fallocate fcntl fd-fork fiemap file-ioctl filehole filename flock fpunch fsize fstat getdent handle hdd inode-flags io iomix lease link locka lockf lockmix lockofd metamix mknod open pseek rename symlink sync-file touch umask unlink utime xattr aio readahead seek"
# one stressor at a time, 2 instances, $SECS s, --verify; $1 = tag
phase() {
	local tag=$1 bad=0
	for s in $STRESSORS; do
		timeout $((SECS + 120)) sh $S/$H8 "mkdir -p ~/soak && cd ~/soak && stress-ng --$s 2 --timeout ${SECS}s --verify --temp-path ~/soak 2>&1 | tail -n 4; echo rc=\$?; rm -rf ~/soak/*" 2>&1 | clean > $OUT/$tag-$s.txt
		if $VM true 2>/dev/null; then
			r=$(grep -o "passed: [0-9]*\|failed: [0-9]*\|skipped: [0-9]*\|untrustworthy[^,]*\|not implemented\|not supported\|Timeout\|fail:.*" $OUT/$tag-$s.txt | tr '\n' ' ')
			echo "$tag $s: $r" >> $OUT/stressors.txt
		else
			log "$tag $s: VM NOT ANSWERING"; shot $tag-$s-kdl; bad=$((bad+1)); cold
		fi
	done
	log "$tag: $(grep -c "^$tag .*failed: [1-9]" $OUT/stressors.txt) stressors with failures, $bad hangs"
}
crashes() {
	# hard reset during writes (and syncs), 4 times; boot replays the journal
	local t=$1
	for c in 1 2 3 4; do
	$VM 'mkdir -p ~/soak && cd ~/soak && (nohup stress-ng --hdd 2 --dir 2 --rename 2 --xattr 2 --metamix 2 --timeout 300s --temp-path ~/soak > /dev/null 2>&1 &) ; (nohup sh -c "while true; do sync; sleep 3; done" > /dev/null 2>&1 &) ; sleep 1; echo started' >/dev/null 2>&1
	sleep $((20 + c * 7))
	log "$t crash $c: before reset: $($VM 'ps | grep -c "[s]tress-ng"; find ~/soak | wc -l' 2>&1 | clean | tr "\n" " ")(stress-ng procs, files)"
	$PVE POST /nodes/pve/qemu/$ID/status/reset >/dev/null && log "$t crash $c: reset"
	sleep 30
	if waitssh 60; then log "$t crash $c: up again, files in ~/soak: $($VM 'find ~/soak | wc -l' 2>&1 | clean)"; fsck $t-crash$c; $VM 'rm -rf ~/soak' >/dev/null 2>&1
	else log "$t crash $c: NO BOOT"; shot $t-crash$c-noboot; break; fi
	done
}
fsck() {
	timeout 900 sh $S/$H8 'checkfs -c /boot 2>&1 | grep -v "nodes processed"' 2>&1 | clean > $OUT/checkfs-$1.txt
	log "checkfs $1: $(grep -o "[0-9]* nodes checked\|[0-9]* blocks not allocated\|[0-9]* blocks already set\|[0-9]* blocks could be freed" $OUT/checkfs-$1.txt | tr "\n" " ")other lines before the summary: $(sed "/nodes checked/,\$d" $OUT/checkfs-$1.txt | grep -c .)"
}
r=$($PVE POST /nodes/pve/qemu/$ID/snapshot -d snapname=$SNAP -d description=nvmm-audit-bfs-fuzz); waittask "$r" && log "snapshot $SNAP made" || { log "snapshot FAILED"; exit 1; }
BFS=$($VM 'md5sum < ~/bfsk/bfs-fixed' 2>&1 | clean | cut -c1-8)
$VM 'mkdir -p ~/bfsk/np-aside && mv /boot/home/config/non-packaged/add-ons/kernel/file_systems/bfs?* ~/bfsk/np-aside/ && echo "moved aside: $(ls ~/bfsk/np-aside | wc -l) bfs test add-ons"' 2>&1 | clean | tee -a $OUT/log
if [ "${STOCKCRASH:-0}" = 1 ]; then
	fsck stock-start
	crashes stock
fi
if [ "${STOCK:-1}" = 1 ]; then
	fsck stock-before
	phase stock
	fsck stock-after
fi
log "fixed bfs $BFS"
timeout 900 sh $S/$H8 '
cd ~/bfsk && P=$(ls /system/packages/haiku-r1*-'"$ARCH"'.hpkg | head -1) && echo pkg=$P &&
rm -rf c && mkdir c && package extract -C c $P &&
cp bfs-fixed c/add-ons/kernel/file_systems/bfs &&
sed -i "s/^version\t\(.*\)-[0-9]*\$/version\t\1-132/" c/.PackageInfo && grep "^version" c/.PackageInfo &&
package create -C c haiku-bfsfz.hpkg > /dev/null && echo created && rm -rf c &&
pkgman install -y ~/bfsk/haiku-bfsfz.hpkg 2>&1 | tail -n 2; sync; sync' 2>&1 | clean | tee -a $OUT/log
sleep 5
cold
RUN=$($VM 'md5sum < /boot/system/add-ons/kernel/file_systems/bfs' 2>&1 | clean | cut -c1-8)
log "booted; installed bfs $RUN (want $BFS)"
[ "$RUN" = "$BFS" ] || { log "fixed bfs not active"; finish; }
# old unfixed BFS test add-ons in non-packaged also run identify on every
# registered image; move them aside (the rollback at the end restores them)
fsck fixed-before
if [ "${CRASHONLY:-0}" = 0 ]; then
phase fixed
fsck fixed-after
# concurrent mix: 10 minutes
timeout 900 sh $S/$H8 'mkdir -p ~/soak && cd ~/soak && stress-ng --hdd 2 --dir 2 --dentry 2 --rename 2 --link 2 --symlink 2 --xattr 2 --metamix 2 --filename 2 --iomix 2 --timeout 600s --verify --temp-path ~/soak 2>&1 | tail -n 8; rm -rf ~/soak/*' 2>&1 | clean > $OUT/mix.txt
$VM true 2>/dev/null && log "mix: $(grep -o 'passed: [0-9]*\|failed: [0-9]*' $OUT/mix.txt | tr '\n' ' ')" || { log "mix: VM NOT ANSWERING"; shot mix-kdl; cold; }
fsck after-mix
# filerace and revio stall stock bfs (no KDL; ssh or I/O gone for minutes): last
STRESSORS="filerace revio" phase fixed-last
fsck after-filerace
fi
crashes fixed
$VM 'grep -c "BFS panics\|Disk corrupted" /var/log/syslog' 2>&1 | clean >> $OUT/log
finish
