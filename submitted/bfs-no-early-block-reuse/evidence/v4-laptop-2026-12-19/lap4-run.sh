#!/bin/bash
# lap4-run.sh: laptop (x86_64, real hardware, USB hard disk): PR 3 v4 speed with normal free space, A/B/A/B (v4 stock v4 stock),
# kernel main 76688df9fd for both (54d00fb2), bfs stock 83642875 / v4 63fc4d8b; then the stock 3092 package restored and checked.
cd <scratchpad>/i1448 || exit 1
L="timeout 1800 sh ../headless/lap.sh"; C() { grep -v "post-quantum\|store now\|pq.html"; }; A=<scratchpad>/askpass.sh
OUT=run-lap4-$(date +%H%M); mkdir -p $OUT; STOCK='~/perf/pkg/haiku-r1~beta6_hrev60072_3092-1-x86_64.hpkg'
booked() { tac <scratchpad>/t15585/COORDINATION.md | grep -m1 "LAPTOP.*BOOKED\|LAPTOP.*RELEASED" | grep -q "bfs-reset.*LAPTOP BOOKED" || { echo "LAPTOP NOT BOOKED BY ME"; exit 1; }; }
waitup() { sleep 75; for j in $(seq 1 60); do timeout 15 sh ../headless/lap.sh true >/dev/null 2>&1 && return 0; sleep 5; done; return 1; }
sums() { timeout 120 sh ../headless/lap.sh 'md5sum < /boot/system/kernel_x86_64 | cut -c1-8; md5sum < /boot/system/add-ons/kernel/file_systems/bfs | cut -c1-8' 2>&1 | C | tr '\n' ' '; }
restore() { echo "== $(date +%T) restore stock"; $L "pkgman install -y $STOCK 2>&1 | tail -n 1; sync; (shutdown -r >/dev/null 2>&1 &)" 2>&1 | C
	waitup || { echo "LAPTOP NOT BACK after restore"; exit 1; }; s=$(sums); echo "after restore: $s" | tee -a $OUT/sums.txt
	[ "$s" = "088ec583 444af93b " ] && echo "STOCK RESTORED" || echo "STOCK NOT RESTORED"; }
booked
for f in kernel_x86_64 bfs-stock bfs-v4 speed.pl lap4-remote.sh; do
	SSH_ASKPASS=$A SSH_ASKPASS_REQUIRE=force DISPLAY=:0 ssh -o LogLevel=ERROR -o ConnectTimeout=10 user@<lan-prefix>.130 "mkdir -p ~/lap4; cat > ~/lap4/$f; md5sum < ~/lap4/$f | cut -c1-32" < ../lap4/$f 2>&1 | C | grep -qx "$(md5sum < ../lap4/$f | cut -c1-32)" || { echo "UPLOAD $f FAILED"; exit 1; }; done
echo "stock before: $(sums)" | tee $OUT/sums.txt
$L 'bash ~/lap4/lap4-remote.sh make' 2>&1 | C | tee $OUT/make.txt; [ "$(grep -c "package .* ok" $OUT/make.txt)" = 2 ] || { echo "PACKAGES FAILED"; exit 1; }
n=0; for v in v4 stock v4 stock; do n=$((n+1))
	echo "== $(date +%T) install $v"; $L "pkgman install -y ~/lap4/p-$v/haiku-lap4.hpkg 2>&1 | tail -n 1; sync; (shutdown -r >/dev/null 2>&1 &)" 2>&1 | C
	waitup || { echo "LAPTOP NOT BACK after install $v (needs a hand at the keyboard)"; exit 1; }
	s=$(sums); want="54d00fb2 $([ $v = v4 ] && echo 63fc4d8b || echo 83642875) "; echo "$v loaded: $s" | tee -a $OUT/sums.txt
	[ "$s" = "$want" ] || { echo "WRONG BUILD LOADED ($s, want $want)"; restore; exit 1; }
	$L "bash ~/lap4/lap4-remote.sh speed $v $n" 2>&1 | C | tee $OUT/speed-$v-$n.txt | grep -E "^####|^create|^delete|^write1g|^copy|^rmtree|^mixsteps|checkfs|panics|NOT|FAILED|CANNOT"
	grep -q "SPEED-END" $OUT/speed-$v-$n.txt || { echo "SPEED RUN INCOMPLETE"; restore; exit 1; }
done
restore
$L 'rm -rf ~/lap4; ls -d ~/lap4 2>&1 | head -1' 2>&1 | C
echo "== $(date +%T) done"
