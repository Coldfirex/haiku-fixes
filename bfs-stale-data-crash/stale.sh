#!/bin/bash
# stale.sh <vm id> <rounds>: crash test for "a file comes back with a deleted
# file's data". Own snapshot first; each round: mkfs the 4 GiB test disk,
# stalecrash prep (1 GiB SECRET, deleted), stalecrash run (no fsync), hard
# reset after 5..25 s, mount (journal replay), stalecrash check, checkfs.
# Rolls back and deletes the snapshot at the end.
ID=$1; N=${2:-5}; A=<askpass>
S=<scratchpad>
cd $S/stale || exit 1
OUT=$S/stale/out-$ID-$(date +%m%d-%H%M); mkdir -p $OUT
ROOT="ssh -i <root key> -o IdentitiesOnly=yes -o LogLevel=ERROR root@<lan-prefix>.240"
V() { timeout ${T:-120} sh $S/headless/vm$ID.sh "$@" 2>&1 | grep -v "post-quantum\|store now\|pq.html"; }
log() { echo "[$(date +%T)] $*" | tee -a $OUT/log; }
waitup() { sleep 20; for k in $(seq 1 60); do T=15 V uptime 2>/dev/null | grep -q " up " && return 0; sleep 5; done; return 1; }
SNAP=stale-claude

log "=== stale.sh VM $ID, $N rounds"
$ROOT "qm snapshot $ID $SNAP" >/dev/null 2>&1 || { log "STOP: snapshot failed"; exit 1; }
log "snapshot $SNAP taken"

tr -d '\r' < stalecrash.c | SSH_ASKPASS=$A SSH_ASKPASS_REQUIRE=force DISPLAY=:0 timeout 60 ssh -o LogLevel=ERROR -o ConnectTimeout=10 user@<lan-prefix>.120 "mkdir -p ~/stale && cat > ~/stale/stalecrash.c" && T=60 V "cd ~/stale && echo size \$(wc -c < stalecrash.c) && { if [ \$(getarch) = x86_gcc2 ]; then setarch x86 gcc -O2 -Wall -o stalecrash stalecrash.c; else gcc -O2 -Wall -o stalecrash stalecrash.c; fi; } && echo BUILD-OK" | tee -a $OUT/log | grep -q BUILD-OK || { log "STOP: build failed"; exit 1; }
K=$(T=20 V 'md5sum < /boot/system/kernel_x86* | cut -c1-8; md5sum < /boot/system/add-ons/kernel/file_systems/bfs | cut -c1-8' | tr '\n' ' ')
log "kernel/bfs: $K"

for r in $(seq 1 $N); do
	R=$OUT/round$r.txt
	T=600 V 'DEV=$(sh ~/t15585/crash/dev.sh) || { echo "NO TEST DISK"; exit 1; }
		df | grep -q "$DEV\|/stalevol" && unmount /stalevol
		mkfs -q -t bfs $DEV stalevol >/dev/null 2>&1 || { echo MKFS FAILED; exit 1; }
		mkdir -p /stalevol; mount -t bfs $DEV /stalevol || { echo MOUNT FAILED; exit 1; }
		echo "dev $DEV"; ~/stale/stalecrash prep /stalevol 1024' > $R 2>&1
	grep -q "^prep: " $R || { log "STOP: round $r prep failed: $(tail -2 $R)"; break; }
	T=200 V 'nohup ~/stale/stalecrash run /stalevol 120 0 0 20 3000 > ~/stale/run.out 2>&1 &' >/dev/null 2>&1
	d=$((10 + RANDOM % 51)); sleep $d
	n=$(T=15 V 'tail -1 ~/stale/run.out')
	$ROOT "qm reset $ID" >/dev/null 2>&1
	log "round $r: reset after ${d}s (last progress: $n)"
	waitup || { log "STOP: VM not back"; break; }
	T=900 V 'DEV=$(sh ~/t15585/crash/dev.sh); mkdir -p /stalevol; mount -t bfs $DEV /stalevol || { echo "MOUNT FAILED"; exit 1; }
		echo "files: $(ls /stalevol | wc -l)"; ls -la /stalevol | grep -v " f[0-9]" | head -5; cat ~/stale/run.out | tail -3
		~/stale/stalecrash check /stalevol; echo "check rc $?"
		checkfs -c /stalevol; echo "checkfs rc $?"
		unmount /stalevol; echo "unmount rc $?"' >> $R 2>&1
	log "round $r: $(grep '^check:' $R) | $(grep 'check rc\|checkfs rc' $R | tr '\n' ' ')"
done

log "rolling back"
$ROOT "qm rollback $ID $SNAP && qm start $ID; qm delsnapshot $ID $SNAP" >> $OUT/log 2>&1
waitup && log "back: $(T=15 V uptime)"
log "snapshots: $($ROOT "qm listsnapshot $ID" | tr -s ' ' | tr '\n' ' ')"
log "=== done"
