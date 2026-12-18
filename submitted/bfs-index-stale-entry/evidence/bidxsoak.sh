#!/bin/bash
# bidxsoak.sh: VM 109 (x86 gcc2): soak of the bfs index fix: 3 x (stress-ng file stressors, hard reset after 5 min, index and checkfs check).
# kernel and bfs built in ~/perf32/tree from bfs-index-stale-entry (fix) and idx-base (main f975fabb3d), packed
# into the installed haiku package (kernel + bfs replaced, as the 32-bit BFS tests of headless-boot do).
# Per build: install, restart, prove kernel and bfs md5, then 2 rounds of prep / hard reset / check. Rollback.
P=$SCRATCH; cd $P; export SSH_ASKPASS=$P/askpass.sh SSH_ASKPASS_REQUIRE=force DISPLAY=:0
ID=109; IP=<vm>; KM=5106ec28; KF=kernel_x86; H=user@$IP
V="timeout 9000 ssh -o LogLevel=ERROR -o ConnectTimeout=15 -o ServerAliveInterval=30 -o ServerAliveCountMax=4 $H"
R="timeout 600 ssh -i $HOME/.ssh/proxmox_root_ed25519 -o IdentitiesOnly=yes root@<proxmox-host>"; DEV=/dev/disk/scsi/0/0/0/raw; O=bidxsoak
up() { local i; for i in $(seq 1 60); do sleep 8; [ "$(timeout 25 ssh -o LogLevel=ERROR -o ConnectTimeout=10 $H 'echo up' 2>/dev/null)" = up ] && { sleep 20; return 0; }; done; echo "VM NOT BACK"; exit 1; }
[ "$($R "qm listsnapshot $ID" | grep -c -- '->')" = 2 ] || { echo "another snapshot is there"; exit 1; }
[ "$($V "md5sum < /boot/system/$KF | cut -c1-8")" = $KM ] || { echo "not plain 2732"; exit 1; }
$V sync; $R "qm snapshot $ID perf-claude --description 'perf-scaling 4b00da: BFS stale index entry crash test (32-bit); rolled back after' > /dev/null 2>&1; qm listsnapshot $ID" | grep -q perf-claude || { echo "no snapshot"; exit 1; }
$V 'mkdir -p ~/bidx' && for f in vm108build.bundle bidx.bundle; do $V "cat > ~/bidx/$f" < $f || exit 1; done; tr -d '\r' < bidxsoak-remote.sh | $V 'cat > ~/bidxsoak-remote.sh'
$V 'bash -s' <<'REMOTE' | tee $O-build.out
export LIBRARY_PATH="%A/lib:/boot/system/lib"; . /boot/system/boot/SetupEnvironment 2>/dev/null
W=~/bidx; T=~/perf32/tree; cd $T && git checkout -q -f --detach && [ -d generated ] || { echo "no usable ~/perf32/tree"; exit 1; }
git fetch -q $W/vm108build.bundle '+refs/heads/perf-main:refs/heads/perf-main' && git fetch -q $W/bidx.bundle '+refs/heads/*:refs/heads/*' || { echo "source failed"; exit 1; }
A=$T/generated/objects/haiku/x86_gcc2/release; O=$A/add-ons/kernel/file_systems/bfs; mkdir -p $W/b
for b in fix base; do cd $T; [ $b = fix ] && git checkout -q -f bfs-index-stale-entry || git checkout -q -f idx-base; git log --oneline -1
	[ "$(git rev-parse HEAD)" = "$([ $b = fix ] && echo e85b9df6b9ec0684619c1281fc4e9be2608fc8be || echo f975fabb3d9d985ec3e350f2ae782d17a5ecf5b6)" ] || { echo "WRONG SOURCE $b"; exit 1; }
	rm -rf $O; [ $b = fix ] && find $A/system/kernel -name kernel_x86 -type f -delete 2>/dev/null
	cd generated; for try in 1 2 3 4; do jam -q -j2 kernel_x86 bfs > $W/jam-$b.log 2>&1 < /dev/null; rc=$?; echo "jam $rc $(date +%H:%M)"; [ $rc = 0 ] && break; grep -aq "No space left on device" $W/jam-$b.log || break; done
	[ $rc = 0 ] && [ -f $O/bfs ] || { grep -aE 'error|failed' $W/jam-$b.log | head; exit 1; }
	c=$(nm $O/bfs | grep -c _RemoveByValue); echo "$b: _RemoveByValue symbols $c"; { [ $b = fix ] && [ $c -ge 1 ]; } || { [ $b = base ] && [ $c = 0 ]; } || { echo "STALE BUILD $b"; exit 1; }
	cp $O/bfs $W/b/bfs-$b || exit 1; done
cd $T; git checkout -q -f --detach
F=$(find $A/system/kernel -name kernel_x86 -type f); [ $(echo $F | wc -w) = 1 ] || { echo "KERNEL FILES: $F"; exit 1; }; cp $F $W/b/kernel
cd $W; P=$(ls /system/packages/haiku-r1*-x86_gcc2.hpkg | head -1); n=9401
for b in fix base; do rm -rf c; mkdir c && package extract -C c $P || exit 1
	[ -f c/kernel_x86 ] && [ -f c/add-ons/kernel/file_systems/bfs ] || { echo "WRONG PATHS"; exit 1; }
	cp b/kernel c/kernel_x86; cp b/bfs-$b c/add-ons/kernel/file_systems/bfs
	sed -i 's/^version\t\(.*\)-[0-9]*$/version\t\1-'$n'/' c/.PackageInfo; grep -q -- "-$n\$" c/.PackageInfo || { echo "version not set"; exit 1; }; n=$((n+1))
	package create -C c haiku-$b.hpkg > /dev/null || exit 1
	echo "BUILT $b bfs $(md5sum < b/bfs-$b | cut -c1-8) kernel $(md5sum < b/kernel | cut -c1-8)"; done; rm -rf c; sync
REMOTE
[ $(grep -c '^BUILT' $O-build.out) = 2 ] || { echo "NO BUILD, snapshot kept"; exit 1; }
for b in fix; do BM=$(sed -nE "s/^BUILT $b bfs ([0-9a-f]+).*/\1/p" $O-build.out); KB=$(sed -nE "s/^BUILT $b .* kernel ([0-9a-f]+)/\1/p" $O-build.out)
	$V "pkgman uninstall -y haiku_devel > /dev/null 2>&1; pkgman install -y ~/bidx/haiku-$b.hpkg 2>&1 | grep -E 'grade|problem|requires'; sync"; $R "qm shutdown $ID --timeout 90 --forceStop 1 > /dev/null 2>&1; qm start $ID"; up
	[ "$($V 'md5sum < /boot/system/add-ons/kernel/file_systems/bfs | cut -c1-8')" = "$BM" ] && [ "$($V "md5sum < /boot/system/$KF | cut -c1-8")" = "$KB" ] || { echo "WRONG BFS OR KERNEL LOADED PATH"; exit 1; }; echo "== $b: bfs $BM kernel $KB in place"
	for r in 1 2 3; do $V "bash ~/bidxsoak-remote.sh start $DEV soak$r" | tee $O-soak$r-start.out; grep -q START-DONE $O-soak$r-start.out || { echo "START FAILED, VM left as it is"; exit 1; }
		sleep 300; $R "qm reset $ID"; sleep 10; up; $V "bash ~/bidxsoak-remote.sh check $DEV soak$r" | tee $O-soak$r-check.out; grep -q "CHECK-DONE" $O-soak$r-check.out || { echo "CHECK DID NOT END, VM left as it is"; exit 1; }
		$V "tail -4 ~/bidxsoak-soak$r.log" | tee -a $O-soak$r-check.out; done; done
$R "qm stop $ID; sleep 2; qm rollback $ID perf-claude > /dev/null 2>&1 && echo rolled back && qm delsnapshot $ID perf-claude > /dev/null 2>&1; qm start $ID; qm listsnapshot $ID | cut -c1-50"
up; [ "$($V "md5sum < /boot/system/$KF | cut -c1-8")" = $KM ] && echo "plain 2732 again"; $V "ls -d ~/bidx 2>&1"; echo BIDXSOAK-DONE
