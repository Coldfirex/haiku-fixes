#!/bin/bash
# image check test: forced failures of stat(), deleting and renaming a mounted image, real low memory. The kernel logs IMCTEST for every failed check.
W=~/bcx; L=$W/bcx.log; M=/bcxm; exec > $L 2>&1; bad=0; cd $W; rm -f failstat sshw.stop; rm -rf deep
F() { echo "FAIL $*"; bad=$((bad+1)); }; P() { echo "PASS $*"; }
boot() { cat /var/log/syslog.old /var/log/syslog 2>/dev/null | awk '/Welcome to kernel debugger output/{n=0} {a[n++]=$0} END{for(i=0;i<n;i++)print a[i]}'; }
low() { boot | grep -aEc "low resource (pages|memory):"; }
hog() { ~/bcx/memhog 3 $1 > ~/bcx/hog.out 2>&1 & v=$!; }
wmin() { while kill -0 $v 2>/dev/null; do sleep 1; done; m=$(sed -n 's/^memhog: lowest free MB //p' ~/bcx/hog.out); [ -n "$m" ] || m="unknown, memhog was killed"; }
mkdir -p ~/config/settings/system/debug_server; echo "default_action kill" > ~/config/settings/system/debug_server/settings	# close crashed programs, don't ask
(while [ ! -e $W/sshw.stop ]; do sleep 10; ps > $W/ps.out 2>/dev/null && [ -s $W/ps.out ] && ! grep -q "bin/sshd -D" $W/ps.out && { echo "sshd restarted $(date +%T)"; nohup /boot/system/bin/sshd -D > /dev/null 2>&1 < /dev/null & }; done) &
mnt() { [ -e $M/keep ]; }
new() { I=$1; dd if=/dev/zero of=$I bs=1M count=64 2>/dev/null; mkfs -t bfs -q $I IMC < /dev/null > /dev/null 2>&1; mount -t bfs $I $M || { F "mount $I"; return 1; }; for f in $(seq 1 200); do echo "content $f" > $M/f$f; done; echo x > $M/keep; sync; s=$(sum); }
sum() { (cd $M && cat $(seq -f 'f%g' 1 200) 2>&1 | md5sum | cut -c1-32); }
um() { local k; for k in $(seq 1 60); do mnt || return 0; unmount $M 2>/dev/null; sleep 1; done; F "$1: unmount"; }
imc() { boot | grep -a IMCTEST | grep -ac "$1"; }
[ -x $W/memhog ] || gcc -D_DEFAULT_SOURCE -O1 -o $W/memhog $W/memhog.c || F memhog; mkdir -p $M; echo "kernel $(md5sum < /boot/system/kernel_x86* | cut -c1-8)"
D=deep; for i in $(seq 1 25); do D=$D/level$i; done; mkdir -p $D; for d in $(seq 1 25); do p=$(echo $D | cut -d/ -f1-$d); for f in $(seq 1 150); do : > $p/file$f; done; done; sync

echo "--- forced"; new $W/forced.img && mnt && P "mounted" || F "not mounted"
(k=0; while [ ! -e $W/stopw ]; do k=$((k+1)); echo $k > $M/writer 2>/dev/null || { echo "writer: write $k failed"; break; }; sleep 0.1; done; echo "writer: $k writes") & w=$!
sleep 2; touch failstat; sleep 6; rm failstat; sleep 2; touch stopw; wait $w; rm stopw
echo "forced failures $(imc forced)"; if mnt; then [ "$(sum)" = "$s" ] && P "forced: still mounted, contents right" || F "forced: contents"; else F "forced: the volume was unmounted"; fi; um forced

echo "--- rename"; new $W/rename.img; mv $W/rename.img $W/renamed.img; sleep 5; mnt && [ "$(sum)" = "$s" ] && echo "RENAME: still mounted" || echo "RENAME: unmounted"; echo y > $M/after 2>/dev/null; um rename
mount -t bfs $W/renamed.img $M && { [ "$(sum)" = "$s" ] && P "renamed image mounts, contents right" || F "renamed image contents"; um renamed; } || F "renamed image does not mount"
echo "--- delete"; new $W/delete.img; rm $W/delete.img; sleep 5; mnt && F "DELETE: still mounted" || P "DELETE: unmounted"; um delete
echo "--- delete right after creating it again"; o=$bad; new $W/delete.img && echo "AGAIN: mounted" || echo "AGAIN: does not mount"; bad=$o; um again

[ -n "$DRY" ] && { echo "BCX-END bad $bad"; exit; }
echo "--- low memory"; t0=$SECONDS; echo "first use of all memory: $(./memhog 24 420), $((SECONDS-t0)) s"; echo "again: $(./memhog 3 40)"; gone=0
for r in $(seq 1 ${ROUNDS:-14}); do mnt || new $D/low$r.img; b=$(low); i0=$(imc failed); hog 45; (wmin; echo "round $r: lowest free MB $m") & j=$!; sleep 6; e=$((SECONDS+36))
	while [ $SECONDS -lt $e ]; do ls -lR /boot/system/develop/headers > /dev/null 2>&1; echo z > $M/low 2>/dev/null; done; wait $j; wait $v; sleep 3
	if mnt; then [ "$(sum)" = "$s" ] && P "round $r: still mounted, contents right, failed checks $(( $(imc failed) - i0 )), low lines $(( $(low) - b ))" || F "round $r: contents"
	else gone=$((gone+1)); F "round $r: UNMOUNTED, failed checks $(( $(imc failed) - i0 )), low lines $(( $(low) - b ))"; fi; done; um low
echo "rounds in which the volume was unmounted: $gone"; echo "IMCTEST total $(imc failed), forced $(imc forced)"; boot | grep -a IMCTEST | grep -av forced | sed 's/.*so far): //; s,/boot.*/,.../,; s/low[0-9]*/lowN/' | sort | uniq -c; echo "programs that crashed: $(boot | grep -a "entered the debugger" | sed 's/.*Thread [0-9]* of //' | cut -c1-60 | sort | uniq -c | tr '\n' ';')"
echo "low resource lines $(low); panics $(boot | grep -aciE 'PANIC|ASSERT F')"; echo "BCX-END bad $bad"
