#!/bin/bash
# kr2.sh <108|109>: round 2: snapshot bfsfz-claude, repacked haiku package with the
# fixed bfs, cold start with vga=std (KDL on screen), mount every crash image;
# after a hang: screenshot, cold start, go on. Roll back + delete at the end.
ID=$1; [ "$ID" = 108 ] && { H8=vm8.sh; ARCH=x86_64; } || { H8=v109.sh; ARCH=x86_gcc2; }
S0=/c/Users/Alan/AppData/Local/Temp/claude/ca7dd5780012f1f0/6fd6e46e-2c50-4c23-87e4-b7a3508b9f30/scratchpad
S=/c/Users/Alan/AppData/Local/Temp/claude/s/075058039172/scratchpad
H=/c/Users/Alan/AppData/Local/Temp/claude/s/488868204755/scratchpad/headless
OUT=$S/bfsk/r5-$ID; mkdir -p $OUT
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
$VM 'sync; sync' 2>/dev/null
r=$($PVE POST /nodes/pve/qemu/$ID/snapshot -d snapname=$SNAP -d description=nvmm-audit-bfs-fuzz); waittask "$r" && log "snapshot $SNAP made" || { log "snapshot FAILED"; exit 1; }
BFS=$($VM 'md5sum < ~/bfsk/bfs-fixed' 2>&1 | clean | cut -c1-8)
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
$VM 'mkdir -p ~/bfsk/np-aside && mv /boot/home/config/non-packaged/add-ons/kernel/file_systems/bfs?* ~/bfsk/np-aside/ && echo "moved aside: $(ls ~/bfsk/np-aside | wc -l) bfs test add-ons"' 2>&1 | clean | tee -a $OUT/log
timeout 900 sh $S/$H8 "sh ~/bfsk/kmkfs.sh" 2>&1 | clean > $OUT/mkfs.txt
$VM true 2>/dev/null && log "mkfs: $(grep -c "^remount ok" $OUT/mkfs.txt) of 8 remount ok, $(grep -c "MOUNT FAILED" $OUT/mkfs.txt) mount failed" || { log "VM NOT ANSWERING after mkfs"; shot mkfs-kdl; cold; }
IMGS=$($VM 'cd ~/bfsk/img && ls c*/*.img rr/*.img' 2>&1 | clean)
n=0; dead=0
for img in $IMGS; do
	n=$((n+1))
	timeout 300 sh $S/$H8 "sh ~/bfsk/kt.sh $img" 2>&1 | clean > $OUT/$(basename $img).txt
	st=$(grep -c "^done" $OUT/$(basename $img).txt)
	m=$(grep -c "^mounted" $OUT/$(basename $img).txt)
	if $VM true 2>/dev/null; then log "$n $img: alive, mounted $m, finished $st"
	else
		log "$n $img: VM NOT ANSWERING after: $(grep '^step' $OUT/$(basename $img).txt | tail -n 1)"
		shot $(basename $img)-kdl; dead=$((dead+1)); [ $dead -ge 8 ] && break; cold
	fi
done
$VM 'grep -c "BFS panics\|Disk corrupted" /var/log/syslog' 2>&1 | clean >> $OUT/log
log "fixed part: $n images, hangs $dead"
finish
