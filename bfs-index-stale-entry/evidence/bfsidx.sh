#!/bin/bash
# bfsidx.sh: VM 108 (x86_64), snapshot perf-claude: stale size index entry after a crash with the file open.
# bfs built from bidx-old-fix (fix on perf-main 4641666a1f, the 2914 source) and bidx-old-base (perf-main) in ~/bidx, each packed into the 2914
# package (only bfs replaced). Per build: install, restart, prove bfs md5, then 2 rounds of prep / hard reset / check.
# Rollback and snapshot delete at the end.
P=$SCRATCH; cd $P; export SSH_ASKPASS=$P/askpass.sh SSH_ASKPASS_REQUIRE=force DISPLAY=:0
ID=108; IP=<vm108>; KM=d4292f36; H=user@$IP
V="timeout 5000 ssh -o LogLevel=ERROR -o ConnectTimeout=15 -o ServerAliveInterval=30 -o ServerAliveCountMax=4 $H"
R="timeout 600 ssh -i $HOME/.ssh/proxmox_root_ed25519 -o IdentitiesOnly=yes root@<proxmox-host>"; DEV=/dev/disk/scsi/0/0/0/raw; O=bidx
up() { local i; for i in $(seq 1 40); do sleep 8; [ "$(timeout 25 ssh -o LogLevel=ERROR -o ConnectTimeout=10 $H 'echo up' 2>/dev/null)" = up ] && { sleep 20; return 0; }; done; echo "VM NOT BACK"; exit 1; }
[ "$($R "qm listsnapshot $ID" | grep -c -- '->')" = 2 ] || { echo "another snapshot is there"; exit 1; }
[ "$($V "md5sum < /boot/system/kernel_x86_64 | cut -c1-8")" = $KM ] || { echo "not plain 2732"; exit 1; }
$V sync; $R "qm snapshot $ID perf-claude --description 'perf-scaling 4b00da: BFS stale index entry crash test; rolled back after' > /dev/null 2>&1; qm listsnapshot $ID" | grep -q perf-claude || { echo "no snapshot"; exit 1; }
$V 'mkdir -p ~/bidx' && for f in vm108build.bundle bidx-old.bundle bench-src/hpkg/haiku-2914.hpkg; do $V "cat > ~/bidx/$(basename $f)" < $f || exit 1; done; tr -d '\r' < bfsidx-remote.sh | $V 'cat > ~/bfsidx-remote.sh'
$V 'bash -s' <<'REMOTE' | tee $O-build.out
export LIBRARY_PATH=/boot/home/config/non-packaged/lib:/boot/home/config/lib:/boot/system/non-packaged/lib:/boot/system/lib HAIKU_REVISION=hrev60072_2914
W=~/bidx; SRC=~/Desktop/sources/haiku; T=$W/tree; git clone -q --shared --no-checkout $SRC $T && cd $T || { echo "clone failed"; exit 1; }
git fetch -q $W/vm108build.bundle '+refs/heads/perf-main:refs/heads/perf-main' && git fetch -q $W/bidx-old.bundle '+refs/heads/*:refs/heads/*' || { echo "source failed"; exit 1; }
O=$T/generated/objects/haiku/x86_64/release/add-ons/kernel/file_systems/bfs; n=300
for b in fix base; do cd $T; [ $b = fix ] && git checkout -q -f bidx-old-fix || git checkout -q -f perf-main; git log --oneline -1
	sed -i -e 's/: treatAsErrors$/: 1/' -e 's/^\(\tHAIKU_CCFLAGS_.*\)-nostdinc ;/\1-nostdinc -std=gnu17 -fpermissive ;/' build/jam/ArchitectureRules
	if [ ! -d generated ]; then mkdir generated; (cd generated && ../configure > $W/configure.log 2>&1 < /dev/null) || { tail -5 $W/configure.log; exit 1; }; cp -a $SRC/generated/download generated/ 2>/dev/null; fi
	rm -rf $O; cd generated; jam -q -j2 bfs > $W/jam-$b.log 2>&1 < /dev/null; rc=$?; echo "jam $rc $(date +%H:%M)"
	[ $rc = 0 ] && [ -f $O/bfs ] || { grep -aE 'error|failed' $W/jam-$b.log | head; exit 1; }
	c=$(nm $O/bfs | grep -c _RemoveByValue); echo "$b: _RemoveByValue symbols $c"; { [ $b = fix ] && [ $c -ge 1 ]; } || { [ $b = base ] && [ $c = 0 ]; } || { echo "STALE BUILD $b"; exit 1; }
	cd $W; rm -rf k; mkdir k && package extract -C k haiku-2914.hpkg || exit 1; t=k/add-ons/kernel/file_systems/bfs; [ -f $t ] && [ ! -L $t ] && cp $O/bfs $t || { echo "cannot place bfs"; exit 1; }
	sed -i "/^version/s/2914-1/2914-$n/" k/.PackageInfo; grep -q "2914-$n" k/.PackageInfo || exit 1; n=$((n+1)); package create -C k haiku-$b.hpkg > /dev/null || exit 1
	echo "BUILT $b bfs $(md5sum < $t | cut -c1-8) kernel $(md5sum < k/kernel_x86_64 | cut -c1-8)"; rm -rf k; done; sync
REMOTE
[ $(grep -c '^BUILT' $O-build.out) = 2 ] || { echo "NO BUILD, snapshot kept"; exit 1; }
for b in fix base; do BM=$(sed -nE "s/^BUILT $b bfs ([0-9a-f]+).*/\1/p" $O-build.out)
	$V "pkgman uninstall -y haiku_devel > /dev/null 2>&1; pkgman install -y ~/bidx/haiku-$b.hpkg 2>&1 | grep -E 'grade|problem|requires'; sync"; $R "qm shutdown $ID --timeout 90 --forceStop 1 > /dev/null 2>&1; qm start $ID"; up
	[ "$($V 'md5sum < /boot/system/add-ons/kernel/file_systems/bfs | cut -c1-8')" = "$BM" ] || { echo "WRONG BFS LOADED PATH"; exit 1; }; echo "== $b: bfs $BM in place"
	for r in 1 2; do $V "bash ~/bfsidx-remote.sh prep $DEV $b$r" | tee $O-$b$r-prep.out; grep -q PREP-DONE $O-$b$r-prep.out && grep -q "synced, still open" $O-$b$r-prep.out || { echo "PREP FAILED, VM left as it is"; exit 1; }
		$R "qm reset $ID"; sleep 10; up; $V "bash ~/bfsidx-remote.sh check $DEV $b$r" | tee $O-$b$r-check.out; grep -q "CHECK-DONE" $O-$b$r-check.out || { echo "CHECK DID NOT END, VM left as it is"; exit 1; }; done; done
$R "qm stop $ID; sleep 2; qm rollback $ID perf-claude > /dev/null 2>&1 && echo rolled back && qm delsnapshot $ID perf-claude > /dev/null 2>&1; qm start $ID; qm listsnapshot $ID | cut -c1-50"
up; [ "$($V "md5sum < /boot/system/kernel_x86_64 | cut -c1-8")" = $KM ] && echo "plain 2732 again"; $V "ls -d ~/bidx 2>&1"; echo BFSIDX-DONE
