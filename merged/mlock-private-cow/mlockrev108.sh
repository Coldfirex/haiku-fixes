#!/bin/bash
# mlockrev108.sh: VM 108 (x86_64). As mlockcow108.sh try 5 (base 0f06921162 + 85c27c4f69 + #1096 + #1083 + #1088 +
# 9f6d9654aa) plus the PR 1273 review fix fc7c4b666e (p5/0006); package version 2027-95. Stock first: split race 20 s
# + mlockcow_check. Inside snapshot mlock-rev-test: mlockcow_check, mlock_split_race 3 x 120 s (new), private 3 x 120 s,
# shared 2 x 60 s; warm reset after a panic, previous_syslog kept. Rollback + snapshot delete at the end.
M=/c/Users/Alan/AppData/Local/Temp/claude/s/686268761463/scratchpad/mlock
PVE=/c/Users/Alan/AppData/Local/Temp/claude/ca7dd5780012f1f0/6fd6e46e-2c50-4c23-87e4-b7a3508b9f30/scratchpad/pve/pve.sh
V=/c/Users/Alan/AppData/Local/Temp/claude/s/686268761463/scratchpad/vm8.sh
O=$M/mlockrev108.txt; N=108; SNAP=mlock-rev-test
F='WARNING\|vulnerable\|upgraded\|pq.html\|^\*\*'
r() { timeout ${T:-120} sh $V "$1" 2>&1 < /dev/null | grep -v "$F"; }
log() { echo "$(date +%T) $*" | tee -a $O; }
alive() { for i in 1 2 3; do timeout 15 sh $V true > /dev/null 2>&1 < /dev/null && return 0; sleep 10; done; return 1; }
waitboot() { sleep 40; for i in $(seq 1 60); do timeout 15 sh $V true >/dev/null 2>&1 </dev/null && { sleep 10; return 0; }; sleep 5; done; return 1; }
snapcount() { sh $PVE GET /nodes/pve/qemu/$N/snapshot | grep -c "\"name\":\"$SNAP\""; }
eval "$(grep "^export" $V)"; export SSH_ASKPASS_REQUIRE=force DISPLAY=:0
: > $O
log "start; kernel $(r 'uname -v')"

# --- build (no change to the system) ---
r 'mkdir -p ~/al/p5; rm -f ~/al/p5/*.patch' > /dev/null
timeout 120 scp -q -o StrictHostKeyChecking=no $M/archrules.diff $M/mlockcow_check.c $M/mlock_truncate_race_test.c $M/mlock_split_race.c user@192.168.250.133:al/ < /dev/null && timeout 120 scp -q -o StrictHostKeyChecking=no $M/p5/*.patch user@192.168.250.133:al/p5/ < /dev/null || { log "scp failed"; exit 1; }
log "tree: $(T=2400 r 'D=~/al/src; mkdir -p $D && cd $D && { [ -d .git ] || { git init -q && git remote add origin https://github.com/RenkuOS/Source.git; }; } && git fetch -q --depth 1 origin 0f06921162b1e4f7a412905324277384313ac36a && git checkout -q -f FETCH_HEAD && git apply ~/al/archrules.diff && git -c user.name=x -c user.email=x@x am -q ~/al/p5/0*.patch && git log --oneline -6 | tr "\n" " "')"
grep "tree:" $O | tail -1 | grep -q "^[0-9:]* tree: [0-9a-f]* kernel/vm: mark every area of the range" || { log "patches not applied; stopping before any change"; exit 1; }
log "build: $(T=10800 r '. /boot/system/boot/SetupEnvironment; cd ~/al/src && mkdir -p generated && cd generated && { [ -f ../conf.done ] || { ../configure > ~/al/conf.log 2>&1; echo "conf $?"; touch ../conf.done; }; }; for k in 1 2 3; do jam -q -j2 kernel_x86_64 > ~/al/jam.log 2>&1 && break; done; echo "jam $?"; grep -a "error:\|warning:.*vm\.cpp\|know how" ~/al/jam.log | sort -u | head -5' | tr '\n' ' ')"
log "repack: $(T=1200 r 'G=~/al/src/generated; P=~/al/pkg; rm -rf ~/al/pkg; mkdir -p $P; K=$(find $G/objects -type f -name kernel_x86_64 | head -2); [ $(echo "$K" | grep -c .) = 1 ] || { echo "AMBIGUOUS [$K]"; exit 1; }; x=$P/x; mkdir -p $x && package extract -C $x /boot/system/packages/haiku-r1~beta6_hrev60072_2027-1-x86_64.hpkg && dst=$(find $x -type f -name kernel_x86_64) && cp "$K" "$dst" && sed -i "s/^\(version\tr1~beta6_hrev60072_2027\)-1$/\1-95/" $x/.PackageInfo && grep "^version" $x/.PackageInfo && cd $P && package create -C $x haiku-mlockcow.hpkg > /dev/null && md5sum haiku-mlockcow.hpkg "$K" | cut -c1-8 | tr "\n" " "' | tr '\n' ' ')"
[ "$(r '[ -f ~/al/pkg/haiku-mlockcow.hpkg ] && echo PKGOK')" = PKGOK ] || { log "no package; stopping"; exit 1; }
log "tests build: $(r 'cd ~/al && gcc -Wall -O2 -o mlockcow_check mlockcow_check.c 2>&1 | head -3; gcc -Wall -O2 -o mlock_truncate_race_test mlock_truncate_race_test.c 2>&1 | head -3; gcc -Wall -O2 -o mlock_split_race mlock_split_race.c 2>&1 | head -3; ls mlockcow_check mlock_truncate_race_test mlock_split_race | tr "\n" " "')"
log "stock mlock_split_race 20 s: $(T=120 r 'cd ~/al && ./mlock_split_race 20; echo rc=$?' | tr "\n" " ")"
log "stock mlockcow_check: $(r 'cd ~/al && ./mlockcow_check' | tr '\n' '|')"
[ -n "$BUILDONLY" ] && { log "BUILDONLY: stopping before any system change"; exit 0; }
SNG=""  # stress-ng skipped: out-of-memory hang without RLIMIT_MEMLOCK, same with and without the fix (try 5)

# --- snapshot, install, reboot ---
[ "$(snapcount)" = 0 ] || { log "snapshot exists; stopping"; exit 1; }
sh $PVE POST /nodes/pve/qemu/$N/snapshot --data-urlencode "snapname=$SNAP" --data-urlencode "description=mlock PR 1273 review fix test (Claude audits-left a1f533, 2026-12-12); delete after" --data-urlencode "vmstate=0" >/dev/null
for i in $(seq 1 30); do [ "$(snapcount)" = 1 ] && break; sleep 10; done
[ "$(snapcount)" = 1 ] || { log "snapshot missing; stopping"; exit 1; }; sleep 15; log "snapshot taken"
log "install: $(T=600 r 'pkgman install -y ~/al/pkg/haiku-mlockcow.hpkg 2>&1 | tail -2' | tr '\n' ' ')"
r 'shutdown -r' > /dev/null; waitboot || { log "no boot after install"; }
log "running: $(r 'uname -v; ls /boot/system/packages | grep "^haiku-r1"' | tr '\n' ' ')"
# the stock kernel says "Dec  6 2026"; the test kernel is built today
if r 'uname -v' | grep -q "Dec  6 2026"; then
	log "still the stock kernel; no tests, restoring"
else

# --- tests ---
log "fixed mlockcow_check: $(r 'cd ~/al && ./mlockcow_check' | tr '\n' '|')"
run() { # mode seconds index
	start=$(date +%s)
	out=$(T=$(( $2 + 90 )) r "cd ~/al && timeout -k 5 $(( $2 + 15 )) ./mlock_truncate_race_test $2 $1; echo rc=\$?")
	sleep 15
	if echo "$out" | grep -q rc= && alive; then log "$1 #$3: $(echo $out)"; return; fi
	if alive; then log "$1 #$3: no answer, machine up: $(echo $out)"; return; fi
	log "$1 #$3: MACHINE DOWN after $(( $(date +%s) - start )) s; warm reset"
	sh $PVE POST /nodes/pve/qemu/$N/status/reset >/dev/null
	waitboot || { log "no boot after reset"; return 1; }
	P=$M/mlockrev108-prev-$1-$3.txt
	scp -q -o StrictHostKeyChecking=no user@192.168.250.133:/var/log/previous_syslog $P </dev/null
	log "  $(grep -a -m1 'PANIC\|ASSERT' $P | cut -c1-200)"
}
split() { # seconds index
	out=$(T=$(( $1 + 90 )) r "cd ~/al && timeout -k 5 $(( $1 + 15 )) ./mlock_split_race $1; echo rc=\$?")
	sleep 10
	if echo "$out" | grep -q rc= && alive; then log "split #$2: $(echo $out)"; return; fi
	if alive; then log "split #$2: no answer, machine up: $(echo $out)"; return; fi
	log "split #$2: MACHINE DOWN; warm reset"
	sh $PVE POST /nodes/pve/qemu/$N/status/reset >/dev/null
	waitboot || { log "no boot after reset"; return 1; }
	P=$M/mlockrev108-prev-split-$2.txt
	scp -q -o StrictHostKeyChecking=no user@192.168.250.133:/var/log/previous_syslog $P </dev/null
	log "  $(grep -a -m1 'PANIC\|ASSERT' $P | cut -c1-200)"
}
for i in 1 2 3; do split 120 $i || break; done
for i in 1 2 3; do run private 120 $i || break; done
for i in 1 2; do run shared 60 $i || break; done
if [ -n "$SNG" ]; then
	log "stress-ng: $(T=900 r "cd ~/al && $SNG --mlock 2 --mmaptorture 2 --mlockmany 1 -t 180 --metrics-brief 2>&1 | tail -8" | tr '\n' '|')"
	alive || { log "MACHINE DOWN after stress-ng; warm reset"; sh $PVE POST /nodes/pve/qemu/$N/status/reset >/dev/null; waitboot && scp -q -o StrictHostKeyChecking=no user@192.168.250.133:/var/log/previous_syslog $M/mlockrev108-prev-sng.txt </dev/null; log "  $(grep -a -m1 "PANIC\|ASSERT" $M/mlockrev108-prev-sng.txt 2>/dev/null | cut -c1-200)"; }
fi
log "syslog panics/asserts since boot: $(r 'grep -a -c "PANIC\|ASSERT" /var/log/syslog')"
fi

# --- restore ---
log "rolling back"; sh $PVE POST /nodes/pve/qemu/$N/status/stop >/dev/null; sleep 20
sh $PVE POST /nodes/pve/qemu/$N/snapshot/$SNAP/rollback >/dev/null; sleep 40
sh $PVE POST /nodes/pve/qemu/$N/status/start >/dev/null
if waitboot; then sh $PVE DELETE /nodes/pve/qemu/$N/snapshot/$SNAP >/dev/null; sleep 20; log "rolled back; kernel $(r 'uname -v'); snapshot left: $(snapcount)"
else log "VM did not boot after rollback; snapshot kept"; fi
log "done"
