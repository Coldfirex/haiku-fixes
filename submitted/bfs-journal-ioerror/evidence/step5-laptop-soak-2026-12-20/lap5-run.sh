#!/bin/bash
# lap5-run.sh: laptop (x86_64, real hardware, USB hard disk): bfs-journal-ioerror soak, kernel main 76688df9fd (54d00fb2) + bfs ioe 70bedd2d; stock 3092 restored after.
cd <scratchpad>/lap5 || exit 1
L="timeout 1800 sh ../headless/lap.sh"; C() { grep -v "post-quantum\|store now\|pq.html"; }; A=<askpass>
OUT=run-$(date +%H%M); mkdir -p $OUT; STOCK='~/perf/pkg/haiku-r1~beta6_hrev60072_3092-1-x86_64.hpkg'
booked() { tac <scratchpad>/t15585/COORDINATION.md | grep -m1 "LAPTOP BOOKED\|LAPTOP RELEASED" | grep -q "bfs-reset.*LAPTOP BOOKED" || { echo "LAPTOP NOT BOOKED BY ME"; exit 1; }; }
waitup() { sleep 75; for j in $(seq 1 60); do timeout 15 sh ../headless/lap.sh true >/dev/null 2>&1 && return 0; sleep 5; done; return 1; }
sums() { timeout 120 sh ../headless/lap.sh 'md5sum < /boot/system/kernel_x86_64 | cut -c1-8; md5sum < /boot/system/add-ons/kernel/file_systems/bfs | cut -c1-8' 2>&1 | C | tr '\n' ' '; }
restore() { echo "== $(date +%T) restore stock"; $L "pkgman install -y $STOCK 2>&1 | tail -n 1; sync; (shutdown -r >/dev/null 2>&1 &)" 2>&1 | C
	waitup || { echo "LAPTOP NOT BACK after restore"; exit 1; }; s=$(sums); echo "after restore: $s" | tee -a $OUT/sums.txt
	[ "$s" = "088ec583 444af93b " ] && echo "STOCK RESTORED" || echo "STOCK NOT RESTORED"; }
booked
for f in kernel_x86_64 bfs-ioe lap5-remote.sh; do
	tr -d '\r' < $f > /tmp/l5up; [ $f = lap5-remote.sh ] || cp $f /tmp/l5up
	SSH_ASKPASS=$A SSH_ASKPASS_REQUIRE=force DISPLAY=:0 ssh -o LogLevel=ERROR -o ConnectTimeout=10 user@<lan-prefix>.130 "mkdir -p ~/lap5; cat > ~/lap5/$f; md5sum < ~/lap5/$f | cut -c1-32" < /tmp/l5up 2>&1 | C | grep -qx "$(md5sum < /tmp/l5up | cut -c1-32)" || { echo "UPLOAD $f FAILED"; exit 1; }
done; echo "uploaded"
echo "stock before: $(sums)" | tee $OUT/sums.txt
$L 'bash ~/lap5/lap5-remote.sh make' 2>&1 | C | tee $OUT/make.txt; grep -q "package ok" $OUT/make.txt || { echo "PACKAGE FAILED"; exit 1; }
booked; echo "== $(date +%T) install ioe"; $L "pkgman install -y ~/lap5/p/haiku-lap5.hpkg 2>&1 | tail -n 1; sync; (shutdown -r >/dev/null 2>&1 &)" 2>&1 | C
waitup || { echo "LAPTOP NOT BACK after install (needs a hand at the keyboard)"; exit 1; }
s=$(sums); echo "ioe loaded: $s" | tee -a $OUT/sums.txt
[ "$s" = "54d00fb2 70bedd2d " ] || { echo "WRONG BUILD LOADED ($s)"; restore; exit 1; }
$L "bash ~/lap5/lap5-remote.sh soak" 2>&1 | C | tee $OUT/soak.txt | grep -E "^####|^== |successful|unsucc|skipped|NOT|FAILED|CANNOT|unmount|UNMOUNT|checkfs rc"
grep -q "SOAK-END" $OUT/soak.txt || { echo "SOAK INCOMPLETE"; restore; exit 1; }
restore
$L 'rm -rf ~/lap5 /tmp/lap5-cf.txt; ls -d ~/lap5 2>&1 | head -1' 2>&1 | C
echo "== $(date +%T) done"
