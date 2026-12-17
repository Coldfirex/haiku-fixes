#!/bin/bash
# kt.sh <vmid>: kernel of main and main + #1297 (rebased), inside snapshot prw-claude; rolled back at the end.
ID=$1; AR=x86; [ $ID = 108 ] && AR=x86_64; case $ID in 109) PA=x86_gcc2; K=kernel_x86; IP=136;; 108) PA=x86_64; K=kernel_x86_64; IP=133;; *) exit 9;; esac
S=/c/Users/Alan/AppData/Local/Temp/claude/s/829713613765/scratchpad; cd $S/r1297 || exit 9
C=/c/Users/Alan/AppData/Local/Temp/claude/ca7dd5780012f1f0/6fd6e46e-2c50-4c23-87e4-b7a3508b9f30/scratchpad/t15585/COORDINATION.md
PVE=/c/Users/Alan/AppData/Local/Temp/claude/ca7dd5780012f1f0/6fd6e46e-2c50-4c23-87e4-b7a3508b9f30/scratchpad/pve/pve.sh
MAIN=$(git -C /c/Users/Alan/src/RenkuOS-Source rev-parse cd6dde9dff); SNAP=prw-claude; OUT=out-$ID; mkdir -p $OUT
. $S/r1459/vm.sh; cd $S/r1297; VM="ssh -o LogLevel=ERROR -o ConnectTimeout=15 user@192.168.250.$IP"
log() { echo "$(date +%T) $*" | tee -a $OUT/log; }
die() { log "STOP: $*"; exit 1; }
q() { v $IP "$@" < /dev/null; }
up() { v $IP "mkdir -p ~/prw; cat > ~/prw/$1" < $1; [ "$(q "md5sum < ~/prw/$1" | cut -c1-32)" = "$(md5sum < $1 | cut -c1-32)" ] || die "upload $1"; }
snaps() { sh $PVE GET /nodes/pve/qemu/$ID/snapshot | grep -c "\"name\":\"$SNAP\""; }
task() { local u=$(echo "$1" | sed 's/.*"data":"\([^"]*\)".*/\1/') i r; case "$u" in UPID*) ;; *) return 1;; esac
	for i in $(seq 1 90); do r=$(sh $PVE GET /nodes/pve/tasks/$u/status); case "$r" in *'"exitstatus":"OK"'*) return 0;; *'"exitstatus"'*) log "task: $r"; return 1;; esac; sleep 4; done; return 1; }
waitssh() { local i; for i in $(seq 1 60); do T=15 q true >/dev/null 2>&1 && { sleep 10; return 0; }; sleep 5; done; return 1; }
tac $C | grep -m1 "VM $ID.*BOOKED\|VM $ID.*RELEASED" | grep -q "PR watcher: VM $ID BOOKED" || die "VM $ID is not booked by me"
log "=== VM $ID, main $MAIN, $(q 'uname -v')"
[ "$(snaps)" = 0 ] || die "snapshot exists"
q sync; task "$(sh $PVE POST /nodes/pve/qemu/$ID/snapshot -d snapname=$SNAP -d vmstate=0 -d description=PR-watcher-1297)" || die "snapshot"; log "snapshot taken"
finish() { task "$(sh $PVE POST /nodes/pve/qemu/$ID/status/stop)"; sleep 5
	task "$(sh $PVE POST /nodes/pve/qemu/$ID/snapshot/$SNAP/rollback)" || die "rollback failed"
	sh $PVE POST /nodes/pve/qemu/$ID/status/start > /dev/null; sleep 30; waitssh || die "no boot after rollback"
	task "$(sh $PVE DELETE /nodes/pve/qemu/$ID/snapshot/$SNAP)"; log "rolled back: $(q 'uname -v'); snapshots left: $(snaps)"
	echo "- $(date '+%Y-%m-%d %H:%M') PR watcher: VM $ID RELEASED: $(q 'uname -v' | cut -d' ' -f1), snapshot prw-claude rolled back and deleted." >> $C; }
bad() { log "FAILED: $*"; finish; exit 1; }
for f in fix.diff tj.cpp schedmode.c jailmode.c; do up $f; done
cat > $OUT/build.sh <<B
export LIBRARY_PATH=\$LIBRARY_PATH:/boot/system/lib; . /boot/system/boot/SetupEnvironment
cd ~/Desktop/sources/haiku || exit 1
git checkout -q -f . ; git fetch -q https://github.com/RenkuOS/Source.git $MAIN && git checkout -q -f --detach $MAIN; [ "\$(git rev-parse HEAD)" = $MAIN ] || { echo WRONG SOURCE; exit 1; }
cd generated; mkdir -p ~/prw/b
for v in main fix; do
 [ \$v = fix ] && { sleep 2; (cd .. && patch -p1 < ~/prw/fix.diff && touch src/system/kernel/scheduler/scheduler.cpp) || exit 1; }
 find objects/haiku/$PA/release/system/kernel -name 'scheduler.o' -delete; find objects/haiku/$PA/release/system/kernel -name $K -type f -delete
 for t in 1 2 3; do jam -q -j2 $K > ~/prw/jam-\$v.log 2>&1; rc=\$?; [ \$rc = 0 ] && break; done
 echo "\$v jam rc=\$rc, scheduler.cpp warnings \$(grep -a 'scheduler/scheduler.cpp' ~/prw/jam-\$v.log | grep -c warning:)"; [ \$rc = 0 ] || { tail -15 ~/prw/jam-\$v.log; exit 1; }
 F=\$(find objects/haiku/$PA/release/system/kernel -name $K -type f); [ \$(echo \$F | wc -w) = 1 ] || { echo "FILES: \$F"; exit 1; }
 cp \$F ~/prw/b/\$v; echo "\$v _user_set_scheduler_mode: \$(nm -S \$F | grep -w _user_set_scheduler_mode || nm \$F | grep _user_set_scheduler_mode)"
done
grep -rh ENTER_TEAM_JAIL objects --include=*.h | head -2; grep -rh ENTER_TEAM_JAIL objects --include=*.h | grep -o '[0-9]*\$' | head -1 > ~/prw/nr
cp -r ../headers ~/prw/headers
cd ~/prw; md5sum b/*; P=\$(ls /system/packages/haiku-r1*-$PA.hpkg | head -1); n=9401
for v in main fix; do rm -rf c; mkdir c; package extract -C c \$P || exit 1; [ -f c/$K ] || { echo NO $K; exit 1; }; rm -f c/$K; cp b/\$v c/$K
 sed -i 's/^version\t\(.*\)-[0-9]*\$/version\t\1-'\$n'/' c/.PackageInfo; mkdir -p p-\$v; package create -C c p-\$v/haiku-prw.hpkg > /dev/null || exit 1; n=\$((n+1)); done; rm -rf c
N=\$(cat nr); [ -n "\$N" ] || { echo NO SYSCALL NUMBER; exit 1; }
if [ $PA = x86_64 ]; then printf '.globl my_enter_jail\n.globl enter_team_jail\nmy_enter_jail:\nenter_team_jail:\nmov \$%s,%%rax\nmov %%rcx,%%r10\nsyscall\nret\n' \$N > j.S; else printf '.globl my_enter_jail\n.globl enter_team_jail\nmy_enter_jail:\nenter_team_jail:\nmovl \$%s,%%eax\nint \$99\nret\n' \$N > j.S; fi
gcc -c j.S -o j.o && gcc -O2 -Wall -o schedmode schedmode.c && gcc -O2 -Wall -o jailmode jailmode.c j.o || exit 1
CC=g++; [ $PA = x86_gcc2 ] && CC=g++-x86
which \$CC >/dev/null 2>&1 || CC=g++
H=~/prw/headers; \$CC -O1 -o tj -I\$H/private/system -I\$H/private/system/arch/$AR -I\$H/private/kernel/arch/$AR -I\$H/private/shared -I\$H/private/kernel -I\$H/private -I\$H/private/libroot -I\$H/private/fs_shell -I\$H/os/kernel tj.cpp j.o -lnetwork > tj.log 2>&1 && echo "tj ok (\$CC)" || { echo "tj NOT BUILT (\$CC)"; grep -m5 error tj.log; }
sync; echo BUILD-DONE
B
v $IP 'cat > ~/prw/build.sh' < $OUT/build.sh
T=9000 q 'bash ~/prw/build.sh 2>&1' | tee $OUT/build.log | tee -a $OUT/log; grep -q BUILD-DONE $OUT/build.log || { [ -n "$KEEP" ] && exit 1; bad build; }
[ "$(q 'cd ~/prw/b; cmp -s main fix && echo same')" = same ] && bad "kernels are the same"
for x in main fix; do
 q "echo \"\$(md5sum < ~/prw/b/$x | cut -c1-32)  /boot/system/$K\"" > $OUT/man-$x
 log "install $x: $(T=300 q "pkgman install -y ~/prw/p-$x/haiku-prw.hpkg 2>&1 | tail -1; sync")"
 q '(shutdown -r -q </dev/null >/dev/null 2>&1 &)'; sleep 60; waitssh || bad "no boot with $x"
 u=$(q 'perl -MTime::HiRes=clock_gettime,CLOCK_MONOTONIC -e "print int(clock_gettime(CLOCK_MONOTONIC))"' | tail -1); [ "$u" -lt 240 ] || bad "did not restart (up $u s)"
 VERIFY_REBOOTED=1 bash /c/Users/Alan/src/test-tools/verifyload.sh "$VM" $OUT/man-$x loaded > $OUT/ver-$x 2>&1; rc=$?; sed "s/^/verify $x: /" $OUT/ver-$x | tee -a $OUT/log; [ $rc = 0 ] || bad "wrong build"
 T=200 q 'cd ~/prw; echo "--- schedmode"; ./schedmode; echo "exit $?"; echo "--- jailmode"; ./jailmode; echo "exit $?"; [ -x tj ] && { echo "--- team_jail_test"; timeout 60 ./tj 2>&1 | tail -25; echo "exit ${PIPESTATUS[0]}"; }; echo "panics: $(grep -a -c "PANIC" /var/log/syslog)"; ps | grep -cE "app_server|Tracker"' | sed "s/^/$x: /" | tee -a $OUT/log
done
finish; log ALL-DONE
