#!/bin/bash
# fatdl.sh <108|109> <rounds>: FAT sync deadlock, fix then base. Snapshot perf-claude, fat built from
# fat-sync-deadlock (fix) and fsd-base (main f975fabb3d) in its own clone, installed as a non-packaged
# add-on (kernel stays stock), loaded path proven with listimage. Each round: 10 min fatdl-remote.sh.
# On a hang: KDL stack of the stuck sync, hard reset. Rollback and snapshot delete at the end.
P=/c/Users/Alan/AppData/Local/Temp/claude/s/113777346972/scratchpad; cd $P; export SSH_ASKPASS=$P/askpass.sh SSH_ASKPASS_REQUIRE=force DISPLAY=:0
ID=$1; ROUNDS=${2:-3}
case $ID in
108) IP=HOST; KM=d4292f36; KF=kernel_x86_64; ARCH=x86_64;;
109) IP=HOST; KM=5106ec28; KF=kernel_x86; ARCH=x86_gcc2;;
*) echo "usage: fatdl.sh 108|109 [rounds]"; exit 1;;
esac
H=user@$IP; V="timeout 3000 ssh -o LogLevel=ERROR -o ConnectTimeout=15 -o ServerAliveInterval=30 -o ServerAliveCountMax=4 $H"
R="timeout 600 ssh -i $HOME/.ssh/proxmox_root_ed25519 -o IdentitiesOnly=yes root@HOST"; SL=/var/lib/vz/images/$ID/perf-claude-serial.log; DEV=/dev/disk/scsi/0/0/0/raw
NP=/boot/system/non-packaged/add-ons/kernel/file_systems; O=fat$ID
up() { local i; for i in $(seq 1 40); do sleep 8; [ "$(timeout 25 ssh -o LogLevel=ERROR -o ConnectTimeout=10 $H 'echo up' 2>/dev/null)" = up ] && { sleep 20; return 0; }; done; echo "VM NOT BACK"; exit 1; }
[ "$($R "qm listsnapshot $ID" | grep -c -- '->')" = 2 ] || { echo "another snapshot is there"; exit 1; }
[ "$($V "md5sum < /boot/system/$KF | cut -c1-8")" = $KM ] || { echo "not plain 2732"; exit 1; }
$V "ls $NP 2>/dev/null | grep -c fat" | grep -q '^0$' || { echo "a non-packaged fat is there already"; exit 1; }
$V sync; $R "qm snapshot $ID perf-claude --description 'perf-scaling 4b00da: FAT sync deadlock test; rolled back after' > /dev/null 2>&1; qm listsnapshot $ID" | grep -q perf-claude || { echo "no snapshot"; exit 1; }
$V 'mkdir -p ~/fdl' && for f in vm108build.bundle fsd.bundle; do $V "cat > ~/fdl/$f" < $f || exit 1; done; tr -d '\r' < fatdl-remote.sh | $V 'cat > ~/fatdl-remote.sh'
$V "ARCH=$ARCH bash -s" <<'REMOTE' | tee $O-build.out
[ $ARCH = x86_64 ] && export LIBRARY_PATH=/boot/home/config/non-packaged/lib:/boot/home/config/lib:/boot/system/non-packaged/lib:/boot/system/lib || { export LIBRARY_PATH="%A/lib:/boot/system/lib"; . /boot/system/boot/SetupEnvironment 2>/dev/null; }
W=~/fdl; SRC=~/Desktop/sources/haiku
if [ $ARCH = x86_64 ]; then T=$W/tree; git clone -q --shared --no-checkout $SRC $T && cd $T || { echo "clone failed"; exit 1; }; else T=~/perf32/tree; cd $T && git checkout -q -f --detach || exit 1; fi
git fetch -q $W/vm108build.bundle '+refs/heads/perf-main:refs/heads/perf-main' && git fetch -q $W/fsd.bundle '+refs/heads/*:refs/heads/*' || { echo "source failed"; exit 1; }
O=$T/generated/objects/haiku/$ARCH/release/add-ons/kernel/file_systems/fat
for b in fix base; do cd $T; [ $b = fix ] && git checkout -q -f fat-sync-deadlock || git checkout -q -f fsd-base; git log --oneline -1
	if [ $ARCH = x86_64 ]; then sed -i -e 's/: treatAsErrors$/: 1/' -e 's/^\(\tHAIKU_CCFLAGS_.*\)-nostdinc ;/\1-nostdinc -std=gnu17 -fpermissive ;/' build/jam/ArchitectureRules; fi
	if [ ! -d generated ]; then [ $ARCH = x86_64 ] || { echo "no generated in ~/perf32/tree"; exit 1; }; mkdir generated; (cd generated && ../configure > $W/configure.log 2>&1 < /dev/null) || { tail -5 $W/configure.log; exit 1; }; cp -a $SRC/generated/download generated/ 2>/dev/null; fi
	rm -rf $O; cd generated; for try in 1 2 3 4; do jam -q -j2 fat > $W/jam-$b.log 2>&1 < /dev/null; rc=$?; echo "jam $rc $(date +%H:%M)"; [ $rc = 0 ] && break; grep -aq "No space left on device" $W/jam-$b.log || break; done
	[ $rc = 0 ] && [ -f $O/fat ] || { grep -aE 'error|failed' $W/jam-$b.log | head; exit 1; }
	cp $O/fat $W/fat-$b; echo "BUILT $b fat $(md5sum < $W/fat-$b | cut -c1-8) dosfs_sync size $(nm -S --defined-only $W/fat-$b | grep -E '[ L0-9]dosfs_sync' | awk '{print $2}' | head -1)"; done
git checkout -q -f fsd-base; sync
REMOTE
[ $(grep -c '^BUILT' $O-build.out) = 2 ] || { echo "NO BUILD, snapshot kept"; exit 1; }
[ "$(sed -nE 's/^BUILT fix .* size (.*)/\1/p' $O-build.out)" != "$(sed -nE 's/^BUILT base .* size (.*)/\1/p' $O-build.out)" ] || { echo "fix and base dosfs_sync the same: STALE"; exit 1; }
A=$($R "qm config $ID | sed -n 's/^args: //p'"); $R "qm set $ID --args \"$A -serial file:$SL\" > /dev/null"
for b in fix base; do F=$(sed -nE "s/^BUILT $b fat ([0-9a-f]+).*/\1/p" $O-build.out)
	$V "mkdir -p $NP && cp ~/fdl/fat-$b $NP/fat && sync"; $R "qm shutdown $ID --timeout 90 --forceStop 1 > /dev/null 2>&1; qm start $ID"; up
	[ "$($V "md5sum < $NP/fat | cut -c1-8")" = "$F" ] || { echo "WRONG FAT FILE"; exit 1; }
	for r in $(seq 1 $ROUNDS); do S0=$($R "wc -c < $SL"); $V "bash ~/fatdl-remote.sh $DEV 10 $b$r" 2>&1 | tee $O-$b$r.out
		grep -q "fat image after mount: $NP/fat" $O-$b$r.out || { echo "FAT NOT LOADED FROM $NP"; exit 1; }
		if grep -q "FATDL-END $b$r hang" $O-$b$r.out; then Y=$(sed -nE "s/^FATDL-END $b$r hang ([0-9]+)/\1/p" $O-$b$r.out)
			$R "qm sendkey $ID alt-sysrq-d"; sleep 4; bash kdl.sh $ID "bt $Y" "continue"; sleep 25
			$R "tail -c +$S0 $SL" | tr -d '\033\r' > $O-$b$r-kdl.txt; grep -aE "file map|fatlock|_dosfs_sync|sync_all_files|Translate|get_nth_fat_entry|rw_lock|_mutex_lock" $O-$b$r-kdl.txt | head -12
			$R "qm reset $ID"; up; [ $b = fix ] && { echo "FIX HUNG, VM left as it is"; exit 1; }; break
		fi
		grep -q "FATDL-END $b$r ok" $O-$b$r.out || { echo "ROUND DID NOT END, VM left as it is"; exit 1; }
		$R "tail -c +$S0 $SL" | tr -d '\033\r' | grep -aE "PANIC|ASSERT" | head -5; done; done
$R "qm stop $ID; sleep 2; qm rollback $ID perf-claude > /dev/null 2>&1 && echo rolled back && qm delsnapshot $ID perf-claude > /dev/null 2>&1; [ -n \"$A\" ] && qm set $ID --args \"$A\" > /dev/null || qm set $ID --delete args > /dev/null; rm -f $SL; qm start $ID; qm listsnapshot $ID | cut -c1-50"
up; [ "$($V "md5sum < /boot/system/$KF | cut -c1-8")" = $KM ] && echo "plain 2732 again"; $V "ls $NP 2>&1 | grep -c fat; ls -d ~/fdl 2>&1"; echo FATDL-DONE
