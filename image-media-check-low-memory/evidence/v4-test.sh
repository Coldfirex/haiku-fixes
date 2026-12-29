#!/bin/bash
# image check test: forced failures of stat(), deleting and renaming a mounted image, real low memory. The kernel logs IMCTEST for every failed check.
W=~/bcx; L=$W/bcx.log; M=/bcxm; exec > $L 2>&1; bad=0; cd $W; rm -f failstat sshw.stop; rm -rf deep dir.img; rm -f *.img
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


echo "--- the renamed image a second time"; new $W/twice.img; mv $W/twice.img $W/twice2.img; sleep 3; mkdir -p /bcxm2; if mount -t bfs $W/twice2.img /bcxm2 2>&1; then echo "TWICE: mounted a second time"; unmount /bcxm2; else echo "TWICE: refused"; fi; mnt && echo "TWICE: first one still mounted" || echo "TWICE: first one unmounted"; um twice
echo "--- new image with the name of a renamed one"; new $W/old.img; sync; um old; diskimage register $W/old.img > /dev/null 2>&1; mv $W/old.img $W/old-backup.img; so=$(md5sum < $W/old-backup.img); dd if=/dev/zero of=$W/old.img bs=1M count=64 2>/dev/null; mkfs -t bfs -q $W/old.img IMC < /dev/null > /dev/null 2>&1; if mount -t bfs $W/old.img $M; then [ -e $M/f1 ] && echo "OLDNAME: WRONG IMAGE mounted" || echo "OLDNAME: right image mounted"; echo new > $M/keep; else echo "OLDNAME: does not mount"; fi; um oldname; sync; [ "$(md5sum < $W/old-backup.img)" = "$so" ] && echo "OLDNAME: renamed image unchanged" || echo "OLDNAME: renamed image CHANGED"
echo "--- a directory with the old name"; new $W/dir.img; mv $W/dir.img $W/dir2.img; mkdir $W/dir.img; sleep 4; mnt && echo "DIR: still mounted" || echo "DIR: unmounted"; um dir
echo "--- deleted and replaced at once"; new $W/repl.img; cp $W/dir2.img $W/repl2.img; mv -f $W/repl2.img $W/repl.img; sleep 5; mnt && echo "REPLACED: old image still mounted" || echo "REPLACED: unmounted"; um replaced
echo "--- unregister by path"; new $W/unreg.img; um unreg; diskimage list 2>&1 | grep -c unreg.img; diskimage register $W/unreg.img > /dev/null 2>&1; diskimage unregister $W/unreg.img > /dev/null 2>&1; echo "UNREGISTER: result $?, listed now $(diskimage list 2>/dev/null | grep -c unreg.img)"
echo "--- unregister a deleted image whose folder is gone"; mkdir -p $W/gd; new $W/gd/gone.img; um gone; diskimage register $W/gd/gone.img > /dev/null 2>&1; rm -r $W/gd; [ -x $W/unreg ] || F "no unreg program"; $W/unreg $W/gd/gone.img > gone.out; ge=$?; sed "s/^/GONE: /" gone.out; g=$(diskimage list 2>/dev/null | grep -c gone.img); [ $ge = 0 ] && [ "$g" = 0 ] && P "GONE: device of the deleted image removed" || F "GONE: unregister status $ge, still listed $g"
echo "--- unregister with a relative name that only fits from the root folder"; new $W/rel.img; mkdir -p $W/empty; (cd $W/empty; $W/unreg "${W#/}/rel.img") > rel.out; re=$?; sed "s/^/REL: /" rel.out; sleep 3; g=$(diskimage list 2>/dev/null | grep -c rel.img); [ $re != 0 ] && [ "$g" = 1 ] && mnt && P "REL: refused, image still mounted" || F "REL: unregister status $re, listed $g"; um rel
echo "--- unregister the new image with the old name of a mounted one"; new $W/un.img; mv $W/un.img $W/un2.img; dd if=/dev/zero of=$W/un.img bs=1M count=64 2>/dev/null; mkfs -t bfs -q $W/un.img IMC < /dev/null > /dev/null 2>&1; diskimage unregister $W/un.img 2>&1 | cut -c1-120; sleep 3; mnt && [ "$(sum)" = "$s" ] && echo "UNREGNEW: renamed image still mounted" || echo "UNREGNEW: renamed image UNMOUNTED"; um unregnew
echo "--- the same image through another name"; new $W/link1.img; ln $W/link1.img $W/link2.img 2>/dev/null && { mount -t bfs $W/link2.img /bcxm2 2>&1 && { echo "LINK: hard link mounted a second time"; unmount /bcxm2; } || echo "LINK: hard link refused"; } || echo "LINK: no hard links"; ln -s $W/link1.img $W/link3.img; mount -t bfs $W/link3.img /bcxm2 2>&1 && { echo "LINK: symlink mounted a second time"; unmount /bcxm2; } || echo "LINK: symlink refused"; um link
[ -n "$DRY2" ] && { echo "BCX-END bad $bad"; exit; }
echo "--- low memory"; t0=$SECONDS; echo "first use of all memory: $(./memhog 24 420), $((SECONDS-t0)) s"; echo "again: $(./memhog 3 40)"; gone=0
for r in $(seq 1 ${ROUNDS:-14}); do mnt || new $D/low$r.img; b=$(low); i0=$(imc failed); hog 45; (wmin; echo "round $r: lowest free MB $m") & j=$!; sleep 6; e=$((SECONDS+36))
	while [ $SECONDS -lt $e ]; do ls -lR /boot/system/develop/headers > /dev/null 2>&1; echo z > $M/low 2>/dev/null; mount -t bfs $I /bcxm2 > /dev/null 2>&1 && { twice=$((twice+1)); unmount /bcxm2; }; done; wait $j; wait $v; sleep 3
	if mnt; then [ "$(sum)" = "$s" ] && P "round $r: still mounted, contents right, failed checks $(( $(imc failed) - i0 )), low lines $(( $(low) - b ))" || F "round $r: contents"
	else gone=$((gone+1)); F "round $r: UNMOUNTED, failed checks $(( $(imc failed) - i0 )), low lines $(( $(low) - b ))"; fi; done; um low
echo "rounds in which the volume was unmounted: $gone"; echo "rounds: mounted a second time while memory was short: ${twice:-0}"; echo "IMCTEST total $(imc failed), forced $(imc forced)"; boot | grep -a IMCTEST | grep -av forced | sed 's/.*so far): //; s,/boot.*/,.../,; s/low[0-9]*/lowN/' | sort | uniq -c; echo "programs that crashed: $(boot | grep -a "entered the debugger" | sed 's/.*Thread [0-9]* of //' | cut -c1-60 | sort | uniq -c | tr '\n' ';')"
echo "low resource lines $(low); panics $(boot | grep -aciE 'PANIC|ASSERT F')"; echo "BCX-END bad $bad"
