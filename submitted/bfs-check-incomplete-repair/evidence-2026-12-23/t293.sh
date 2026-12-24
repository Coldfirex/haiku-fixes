# t293.sh: laptop (Dell XPS 15 9560, stock 3596): bfs-check-incomplete-repair v2 on real hardware. Kernel of main fe316a2968
# (VBox build), bfs main.inj / fix2.inj / fix2 (VM 108 build). tt291 per variant (images on /boot), tt292 (checkfs under
# stress-ng on a 4 GiB image file registered with diskimage) on main.inj and fix2. Stock 3596 restored after.
S=$SCRATCH; W=$S/lapn/b290; C=$SCRATCH0/t15585/COORDINATION.md; K0=b661f318; P0=a5f9b537; PK='~/perf/pkg/haiku-r1~beta6_hrev60072_3596-1-x86_64.hpkg'
V() { timeout ${T:-30} sh $S/lap.sh "$1" < /dev/null 2>/dev/null; }; Vin() { timeout 180 sh $S/lap.sh "$1" 2>/dev/null; }
rel() { echo "- $(date "+%F %H:%M") nvmm-audit (alan-be): LAPTOP RELEASED: $1" >> $C; }
up() { sleep 60; for i in $(seq 1 60); do [ -n "$(V uptime)" ] && return 0; sleep 10; done; return 1; }
reg() { V 'cd ~/b293; for d in $(diskimage list 2>/dev/null | grep -o "/dev/disk/virtual/files/[0-9]*/raw"); do diskimage unregister $d > /dev/null 2>&1; done; [ -f img ] || dd if=/dev/zero of=img bs=1M count=4096 2>/dev/null; diskimage register img 2>&1 | tail -1'; }
restore() { echo "== $(date +%T) restore stock ($1)"; V 'for d in $(diskimage list 2>/dev/null | grep -o "/dev/disk/virtual/files/[0-9]*/raw"); do diskimage unregister $d; done' > /dev/null
 T=300 V "pkgman install -y $PK 2>&1 | tail -1; sync"; V '(sleep 1; shutdown -r) > /dev/null 2>&1 &'; sleep 30
 up || { echo "NOT BACK after restore: needs the user"; exit 1; }; k=$(V "md5sum /boot/system/kernel_x86_64 | cut -c1-8"); p=$(V "md5sum < /boot/system/packages/haiku-r1~beta6_hrev60072_3596-1-x86_64.hpkg | cut -c1-8"); dv=$(V 'ls /boot/system/packages | grep -c "^haiku_devel-r1.*3596-1"')
 V 'rm -rf ~/b293' > /dev/null; ak=$(V "md5sum < ~/config/settings/ssh/authorized_keys | cut -c1-8")
 echo "after restore: kernel $k (want $K0), haiku pkg $p (want $P0), devel $dv (want 1), key file ${ak:-MISSING}"; [ "$k" = $K0 ] && [ "$p" = $P0 ] && [ "$dv" = 1 ] && rel "stock 3596 restored and booted (kernel $K0, haiku package $P0, haiku_devel 1); ~/b293 and its 4 GiB image removed. $1" || echo "RESTORE CHECK FAILED, not released"; }
[ "$(V 'md5sum /boot/system/kernel_x86_64 | cut -c1-8')" = $K0 ] || { echo "NOT STOCK, stop"; exit 1; }; [ "$(V 'ps | grep -c "[j]am"')" = 0 ] || { echo "JAM RUNNING, stop"; exit 1; }
[ "$(V "md5sum < $PK | cut -c1-8")" = $P0 ] || { echo "NO RESTORE PACKAGE, stop"; exit 1; }
echo "- $(date '+%F %H:%M') nvmm-audit (alan-be): LAPTOP BOOKED for about 1 h 15 min (checked: released 14:02 by pr-watch, stock 3596, no jam, restore package present): t293, bfs-check-incomplete-repair v2 on real hardware (test kernel + 3 bfs variants, images on the NVMe /boot, 4 reboots), stock restored after." >> $C
V 'rm -rf ~/b293; mkdir -p ~/b293/out'; for f in tt291.sh tt292.sh symcheck.sh idxdmg.pl kernel_x86_64 bfs.main.inj bfs.fix2.inj bfs.fix2; do rm -f $W/.cp; case $f in *.sh|*.pl) tr -d '\r' < $W/$f > $W/.cp;; *) cp $W/out64/$f $W/.cp;; esac; case $f in kernel*|bfs.*) d=out/$f;; *) d=$f;; esac; Vin "cat > ~/b293/$d" < $W/.cp; [ "$(md5sum < $W/.cp | cut -c1-8)" = "$(V "md5sum < ~/b293/$d | cut -c1-8")" ] || { echo "COPY FAILED $f"; V 'rm -rf ~/b293'; rel "t293 stopped before any change (copy failed)."; exit 1; }; done; rm -f $W/.cp; echo "copied"
V 'cd ~/b293; sed -i "s#~/b290#~/b293#g" tt291.sh tt292.sh; sed -i "s#find /dev/disk -name raw#find /dev/disk/virtual -name raw#" tt292.sh; grep -c "find /dev/disk/virtual -name raw" tt292.sh'
for k in main.inj fix2.inj fix2; do s=$(V "bash ~/b293/symcheck.sh ~/b293/out/bfs.$k ~/b293/out/kernel_x86_64"); echo "sym bfs.$k: $s"; echo "$s" | grep -q SYMOK || { V 'rm -rf ~/b293'; rel "t293 stopped before any change (symbols)."; exit 1; }; done
n=0; for k in main.inj fix2.inj fix2; do n=$((n+1))
 T=900 V "cd ~/b293; H=\$(ls /boot/system/packages/haiku-r1*3596*x86_64.hpkg | head -1); rm -rf d; mkdir d; package extract -C d \$H && cp out/kernel_x86_64 d/kernel_x86_64 && cp out/bfs.$k d/add-ons/kernel/file_systems/bfs && sed -i \"s/^\\(version[[:space:]].*\\)-[0-9]*\\\$/\\1-970$n/\" d/.PackageInfo && package create -C d haiku-$k.hpkg > /dev/null 2>&1; rm -rf d; ls haiku-$k.hpkg | wc -l" | grep -q 1 || { echo "PACKAGE $k FAILED"; break; }
 T=300 V "pkgman install -y ~/b293/haiku-$k.hpkg 2>&1 | tail -1; sync"; V "(nohup sleep 999998 > /dev/null 2>&1 &)" > /dev/null; V '(sleep 1; shutdown -r) > /dev/null 2>&1 &'; sleep 30
 up || { echo "NOT UP after install $k: needs the user"; exit 1; }; [ "$(V 'ps | grep -c "[b]in/sleep 999998"')" = 0 ] || { echo "DID NOT REBOOT"; break; }
 v=$(V "[ \"\$(md5sum < ~/b293/out/kernel_x86_64)\" = \"\$(md5sum < /boot/system/kernel_x86_64)\" ] && [ \"\$(md5sum < ~/b293/out/bfs.$k)\" = \"\$(md5sum < /boot/system/add-ons/kernel/file_systems/bfs)\" ] && echo LOADED kernel \$(md5sum < /boot/system/kernel_x86_64 | cut -c1-8) bfs \$(md5sum < /boot/system/add-ons/kernel/file_systems/bfs | cut -c1-8)"); echo "$k: ${v:-MISMATCH}"; [ -n "$v" ] || break
 for t in tt291 tt292; do [ $t = tt292 ] && [ $k = fix2.inj ] && continue; r=res-$k; [ $t = tt292 ] && { r=res292-$k; echo "   image: $(reg | tr '\n' ' ')"; }; e=$(echo $t | tr a-z A-Z)END
  echo "== $(date +%T) $t $k"; V "(nohup sh ~/b293/$t.sh $k kernel_x86_64 > /dev/null 2>&1 &)"; miss=0
  for i in $(seq 1 120); do sleep 20; o=$(T=40 V "cat ~/b293/$r/out.txt; echo __ALIVE__"); case "$o" in *__ALIVE__*) miss=0; echo "$o" | grep -v __ALIVE__ > $W/reslap-$t-$k.txt;; *) miss=$((miss+1)); [ $miss -ge 9 ] && { echo "LAPTOP SILENT in $t $k: needs the user"; exit 1; };; esac; grep -q $e $W/reslap-$t-$k.txt && break; done
  cat $W/reslap-$t-$k.txt | cut -c1-220
 done
done
restore "t293 done"; echo T293END
