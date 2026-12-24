# t304.sh: laptop (stock 3596): vfs-advisory-lock-split A/B on real hardware: kernel of main fe316a2968 built on VM 108
# without (86475344) and with (e22c3347) the two lock fixes, stock bfs. tt303 x2 per kernel. Stock 3596 restored after.
S=$SCRATCH; W=$S/lapn/b294; C=$SCRATCH0/t15585/COORDINATION.md; K0=b661f318; P0=a5f9b537; PK='~/perf/pkg/haiku-r1~beta6_hrev60072_3596-1-x86_64.hpkg'
V() { timeout ${T:-30} sh $S/lap.sh "$1" < /dev/null 2>/dev/null; }; Vin() { timeout 180 sh $S/lap.sh "$1" 2>/dev/null; }
rel() { echo "- $(date "+%F %H:%M") nvmm-audit (alan-be): LAPTOP RELEASED: $1" >> $C; }
up() { sleep 60; for i in $(seq 1 60); do [ -n "$(V uptime)" ] && return 0; sleep 10; done; return 1; }
reg() { V 'cd ~/b304; for d in $(diskimage list 2>/dev/null | grep -o "/dev/disk/virtual/files/[0-9]*/raw"); do diskimage unregister $d > /dev/null 2>&1; done; [ -f img ] || dd if=/dev/zero of=img bs=1M count=4096 2>/dev/null; diskimage register img 2>&1 | tail -1'; }
restore() { echo "== $(date +%T) restore stock ($1)"; V 'for d in $(diskimage list 2>/dev/null | grep -o "/dev/disk/virtual/files/[0-9]*/raw"); do diskimage unregister $d; done' > /dev/null
 T=300 V "pkgman install -y $PK 2>&1 | tail -1; sync"; V '(sleep 1; shutdown -r) > /dev/null 2>&1 &'; sleep 30
 up || { echo "NOT BACK after restore: needs the user"; exit 1; }; k=$(V "md5sum /boot/system/kernel_x86_64 | cut -c1-8"); p=$(V "md5sum < /boot/system/packages/haiku-r1~beta6_hrev60072_3596-1-x86_64.hpkg | cut -c1-8"); dv=$(V 'ls /boot/system/packages | grep -c "^haiku_devel-r1.*3596-1"')
 V 'rm -rf ~/b304' > /dev/null; ak=$(V "md5sum < ~/config/settings/ssh/authorized_keys | cut -c1-8")
 echo "after restore: kernel $k (want $K0), haiku pkg $p (want $P0), devel $dv (want 1), key file ${ak:-MISSING}"; [ "$k" = $K0 ] && [ "$p" = $P0 ] && [ "$dv" = 1 ] && rel "stock 3596 restored and booted (kernel $K0, haiku package $P0, haiku_devel 1); ~/b304 and its 4 GiB image removed. $1" || echo "RESTORE CHECK FAILED, not released"; }
[ "$(V 'md5sum /boot/system/kernel_x86_64 | cut -c1-8')" = $K0 ] || { echo "NOT STOCK, stop"; exit 1; }; [ "$(V 'ps | grep -c "[j]am"')" = 0 ] || { echo "JAM RUNNING, stop"; exit 1; }
[ "$(V "md5sum < $PK | cut -c1-8")" = $P0 ] || { echo "NO RESTORE PACKAGE, stop"; exit 1; }
echo "- $(date '+%F %H:%M') nvmm-audit (alan-be): LAPTOP BOOKED for about 30 min (checked: released 17:40 by pr-watch, stock 3596, no jam): t304, vfs-advisory-lock-split A/B on real hardware (2 test kernels, userland lock tests on /boot, 3 reboots), stock restored after." >> $C
V 'rm -rf ~/b304; mkdir -p ~/b304/out'; for f in tt303.sh lockcases.c getlkrd.c kernel_x86_64.base kernel_x86_64.lk; do rm -f $W/.cp; case $f in *.sh|*.c) tr -d '\r' < $W/$f > $W/.cp;; *) cp $W/$f $W/.cp;; esac; case $f in kernel*) d=out/$f;; *) d=$f;; esac; Vin "cat > ~/b304/$d" < $W/.cp; [ "$(md5sum < $W/.cp | cut -c1-8)" = "$(V "md5sum < ~/b304/$d | cut -c1-8")" ] || { echo "COPY FAILED $f"; V 'rm -rf ~/b304'; rel "t304 stopped before any change (copy failed)."; exit 1; }; done; rm -f $W/.cp; echo copied
V 'cd ~/b304 && gcc -O1 -o lockcases lockcases.c && gcc -O1 -o getlkrd getlkrd.c && echo compiled'
n=0; for k in base lk; do n=$((n+1))
 T=900 V "cd ~/b304; H=\$(ls /boot/system/packages/haiku-r1*3596*x86_64.hpkg | head -1); rm -rf d; mkdir d; package extract -C d \$H && cp out/kernel_x86_64.$k d/kernel_x86_64 && sed -i \"s/^\\(version[[:space:]].*\\)-[0-9]*\\\$/\\1-972$n/\" d/.PackageInfo && package create -C d haiku-$k.hpkg > /dev/null 2>&1; rm -rf d; ls haiku-$k.hpkg | wc -l" | grep -q 1 || { echo "PACKAGE $k FAILED"; break; }
 T=300 V "pkgman install -y ~/b304/haiku-$k.hpkg 2>&1 | tail -1; sync"; V "(nohup sleep 999998 > /dev/null 2>&1 &)" > /dev/null; V '(sleep 1; shutdown -r) > /dev/null 2>&1 &'; sleep 30
 up || { echo "NOT UP after install $k: needs the user"; exit 1; }; [ "$(V 'ps | grep -c "[b]in/sleep 999998"')" = 0 ] || { echo "DID NOT REBOOT"; break; }
 v=$(V "[ \"\$(md5sum < ~/b304/out/kernel_x86_64.$k)\" = \"\$(md5sum < /boot/system/kernel_x86_64)\" ] && echo LOADED kernel \$(md5sum < /boot/system/kernel_x86_64 | cut -c1-8)"); echo "$k: ${v:-MISMATCH}"; [ -n "$v" ] || break
 for r in 1 2; do V "(nohup sh ~/b304/tt303.sh $k$r > /dev/null 2>&1 &)"; for i in $(seq 1 20); do sleep 10; o=$(T=40 V "cat ~/b304/res303-$k$r/out.txt; echo __ALIVE__"); case "$o" in *__ALIVE__*) echo "$o" | grep -v __ALIVE__ > $W/reslap304-$k$r.txt;; esac; grep -q TT303END $W/reslap304-$k$r.txt && break; done
  echo "== $k round $r"; cut -c1-200 $W/reslap304-$k$r.txt; done
done
restore "t304 done"; echo T304END
