#!/bin/bash
# lap6-run.sh: laptop real-hardware soak of block-cache-write-error: kernel 988d66b9, stock 3365 bfs; stock 3365 restored after.
cd <scratchpad>/lap6 || exit 1
L="timeout 1800 sh ../headless/lap.sh"; C() { grep -v "post-quantum\|store now\|pq.html"; }; A=<scratchpad>/askpass.sh
OUT=run-$(date +%H%M); mkdir -p $OUT; STOCK='~/perf/pkg/haiku-r1~beta6_hrev60072_3365-1-x86_64.hpkg'
booked() { tac <scratchpad>/t15585/COORDINATION.md | grep -m1 "LAPTOP BOOKED\|LAPTOP RELEASED" | grep -q "bfs-reset.*LAPTOP BOOKED" || { echo "LAPTOP NOT BOOKED BY ME"; exit 1; }; }
waitup() { sleep 75; for j in $(seq 1 60); do timeout 15 sh ../headless/lap.sh true >/dev/null 2>&1 && return 0; sleep 5; done; return 1; }
sums() { timeout 120 sh ../headless/lap.sh 'md5sum < /boot/system/kernel_x86_64 | cut -c1-8; md5sum < /boot/system/add-ons/kernel/file_systems/bfs | cut -c1-8' 2>&1 | C | tr '\n' ' '; }
restore() { echo "== $(date +%T) restore stock"; $L "pkgman install -y $STOCK 2>&1 | tail -n 1; sync; (shutdown -r >/dev/null 2>&1 &)" 2>&1 | C
	waitup || { echo "LAPTOP NOT BACK after restore"; exit 1; }; s=$(sums); echo "after restore: $s" | tee -a $OUT/sums.txt
	[ "$s" = "ea0c935c 8d4446d7 " ] && echo "STOCK RESTORED" || echo "STOCK NOT RESTORED"; }
booked
for f in kernel_x86_64 lap6-remote.sh; do
	tr -d '\r' < $f > /tmp/l5up; [ $f = lap6-remote.sh ] || cp $f /tmp/l5up
	SSH_ASKPASS=$A SSH_ASKPASS_REQUIRE=force DISPLAY=:0 ssh -o LogLevel=ERROR -o ConnectTimeout=10 user@<lan-prefix>.130 "mkdir -p ~/lap6; cat > ~/lap6/$f; md5sum < ~/lap6/$f | cut -c1-32" < /tmp/l5up 2>&1 | C | grep -qx "$(md5sum < /tmp/l5up | cut -c1-32)" || { echo "UPLOAD $f FAILED"; exit 1; }
done; echo "uploaded"
echo "stock before: $(sums)" | tee $OUT/sums.txt
$L 'bash ~/lap6/lap6-remote.sh make' 2>&1 | C | tee $OUT/make.txt; grep -q "package ok" $OUT/make.txt || { echo "PACKAGE FAILED"; exit 1; }
booked; echo "== $(date +%T) install bcw"; $L "pkgman install -y ~/lap6/p/haiku-lap6.hpkg 2>&1 | tail -n 1; sync; (shutdown -r >/dev/null 2>&1 &)" 2>&1 | C
waitup || { echo "LAPTOP NOT BACK after install (needs a hand at the keyboard)"; exit 1; }
s=$(sums); echo "bcw loaded: $s" | tee -a $OUT/sums.txt
[ "$s" = "988d66b9 8d4446d7 " ] || { echo "WRONG BUILD LOADED ($s)"; restore; exit 1; }
$L "bash ~/lap6/lap6-remote.sh soak" 2>&1 | C | tee $OUT/soak.txt | grep -E "^####|^== |successful|unsucc|skipped|NOT|FAILED|CANNOT|unmount|UNMOUNT|checkfs rc"
grep -q "SOAK-END" $OUT/soak.txt || { echo "SOAK INCOMPLETE"; restore; exit 1; }
restore
$L 'rm -rf ~/lap6 /tmp/lap6-cf.txt; ls -d ~/lap6 2>&1 | head -1' 2>&1 | C
echo "== $(date +%T) done"
