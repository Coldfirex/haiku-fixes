# t303q.sh: VM 108: vfs-advisory-lock-split A/B: kernel of main fe316a2968 (built on VM 108, 86475344) vs the same + the two lock fixes.
S=$SCRATCH; W=$S/lapn/b294; C=$SCRATCH0/t15585/COORDINATION.md; VM=108; ACC=vm8.sh; SN=nvmm303q-claude; K0=b661f318
IMG=/nonexistent-303qa; CFG=/nonexistent-303qb; SER=/tmp/nvmm303q-ser$VM.log
P() { timeout ${T:-120} ssh -i $HOME/.ssh/proxmox_root_ed25519 -o IdentitiesOnly=yes -o ConnectTimeout=10 root@HOST "$1" < /dev/null; }
V() { timeout ${T:-30} sh $S/$ACC "$1" < /dev/null 2>/dev/null; }; Vin() { timeout 180 sh $S/$ACC "$1" 2>/dev/null; }
rel() { echo "- $(date "+%F %H:%M") nvmm-audit (alan-be): VM $VM RELEASED: $1" >> $C; }
cfgmd5() { P "awk '/^\\[/{exit} {print}' /etc/pve/qemu-server/$VM.conf | grep -vE '^(meta|vmgenid|parent):' | md5sum | cut -c1-8"; }
MAC=$(P "qm config $VM | sed -n 's/^net0: virtio=\([0-9A-Fa-f:]*\),.*/\1/p'" | tr A-F a-f)
isvm() { m=$(V "ifconfig 2>/dev/null | grep -io 'address: [0-9a-f:]\{17\}' | head -1" | grep -io "[0-9a-f:]\{17\}" | tr A-F a-f); [ -n "$MAC" ] && [ "$m" = "$MAC" ]; }
waitup() { sleep 45; for i in $(seq 1 60); do u=$(V 'uptime'); [ -n "$u" ] && return 0; sleep 10; done; return 1; }
undo() { echo "== $(date +%T) rollback ($1)"; T=300 P "qm stop $VM 2>&1 | tail -1; qm rollback $VM $SN 2>&1 | tail -1; qm delsnapshot $VM $SN 2>&1 | tail -1; rm -f $IMG $CFG; qm start $VM 2>&1 | tail -1"
 P "tail -c 2000000 $SER" | tr -d '\r' > $W/serial-t303q.txt; P "rm -f $SER"
 waitup; k2=$(V "md5sum /boot/system/kernel_x86_64 | cut -c1-8"); n=$(P "qm listsnapshot $VM" | grep -c $SN); cfg2=$(cfgmd5); sf=$(P "ls $SER $IMG $CFG 2>/dev/null | wc -l"); st=$(P "qm status $VM")
 echo "after rollback: kernel $k2 (want $K0), snapshot left $n, config $cfg2 (want $cfg0), files left $sf, $st"
 ak=$(V "md5sum < ~/config/settings/ssh/authorized_keys | cut -c1-8"); echo "key file after rollback: ${ak:-MISSING} (want 38d6f914)"
 [ "$k2" = $K0 ] && [ "$ak" = 38d6f914 ] && [ "$n" = 0 ] && [ "$cfg2" = "$cfg0" ] && [ "$sf" = 0 ] && rel "rolled back to stock 3596 (kernel $K0), config as before, snapshot $SN deleted, serial log removed, running. $1" || echo "ROLLBACK CHECK FAILED, not released"; }
P "qm listsnapshot $VM" | grep -v "current\|pre-base-update-claude" | grep -q '\->' && { echo "OTHER SNAPSHOT, stop"; exit 1; }
A0=$(P "qm config $VM | sed -n 's/^args: //p'"); case "$A0" in *nvmtest*) ;; *) echo "UNEXPECTED ARGS, stop"; exit 1;; esac; case "$A0" in *" -serial "*|*blkdebug*) echo "ARGS ALREADY CHANGED, stop"; exit 1;; esac
[ "$(V 'md5sum /boot/system/kernel_x86_64 | cut -c1-8')" = $K0 ] || { echo "NOT STOCK, stop"; exit 1; }; cfg0=$(cfgmd5)
echo "- $(date '+%F %H:%M') nvmm-audit (alan-be): VM 108 (booked by me) t303q starts: own snapshot $SN, 2 test packages (kernel of main fe316a2968 without / with the lock fixes), serial log, rollback after." >> $C
T=200 P "qm shutdown $VM --timeout 120 2>&1 | tail -1; qm stop $VM 2>/dev/null"; P "qm snapshot $VM $SN --description 'nvmm-audit (alan-be) t303q; delete after'"; P "qm listsnapshot $VM" | grep -q $SN || { echo "NO SNAPSHOT"; P "qm start $VM"; rel "t303q stopped before any change."; exit 1; }
P "rm -f $SER; qm set $VM --args '$A0 -chardev file,id=ser303,path=$SER,append=on -serial chardev:ser303' 2>&1 | tail -1; qm start $VM 2>&1 | tail -1"
waitup && isvm || { echo "NOT UP"; undo "t303q: not up"; exit 1; }
V "mkdir -p ~/b303/out"; for f in tt303.sh lockcases.c getlkrd.c; do tr -d "\r" < $W/$f | Vin "cat > ~/b303/$f"; done
V 'cd ~/b303 && gcc -O1 -o lockcases lockcases.c && gcc -O1 -o getlkrd getlkrd.c && echo compiled'
Vin "cat > ~/b303/out/kernel.main" < $W/kernel_x86_64.base; Vin "cat > ~/b303/out/kernel.lk" < $W/kernel_x86_64.lk
for k in main lk; do f=$W/kernel_x86_64.base; [ $k = lk ] && f=$W/kernel_x86_64.lk; [ "$(md5sum < $f | cut -c1-8)" = "$(V "md5sum < ~/b303/out/kernel.$k | cut -c1-8")" ] || { echo "COPY FAILED $k"; undo "copy failed"; exit 1; }; done; echo copied
n=0; for k in main lk; do n=$((n+1))
 T=900 V "cd ~/b303; H=\$(ls /boot/system/packages/haiku-r1*3596*x86_64.hpkg); rm -rf d; mkdir d; package extract -C d \$H && cp out/kernel.$k d/kernel_x86_64 && sed -i \"s/^\\(version[[:space:]].*\\)-[0-9]*\\\$/\\1-973$n/\" d/.PackageInfo && package create -C d haiku-$k.hpkg > /dev/null 2>&1; rm -rf d; ls haiku-$k.hpkg | wc -l" | grep -q 1 || { echo "PACKAGE $k FAILED"; break; }
 T=300 V "pkgman install -y ~/b303/haiku-$k.hpkg 2>&1 | tail -1; sync"
 T=200 P "qm shutdown $VM --timeout 120 2>&1 | tail -1; qm stop $VM 2>/dev/null; sleep 3; qm start $VM 2>&1 | tail -1"; waitup || { echo "NOT UP after install $k"; break; }
 v=$(V "[ \"\$(md5sum < ~/b303/out/kernel.$k)\" = \"\$(md5sum < /boot/system/kernel_x86_64)\" ] && echo LOADED \$(md5sum < /boot/system/kernel_x86_64 | cut -c1-8)"); echo "$k: ${v:-MISMATCH}"; [ -n "$v" ] || break
 for r in 1 2; do V "(nohup sh ~/b303/tt303.sh $k$r > /dev/null 2>&1 &)"; for i in $(seq 1 20); do sleep 10; o=$(T=40 V "cat ~/b303/res303-$k$r/out.txt; echo __ALIVE__"); case "$o" in *__ALIVE__*) echo "$o" | grep -v __ALIVE__ > $W/res303-$k$r.txt;; esac; grep -q TT303END $W/res303-$k$r.txt && break; done
  echo "== $k round $r"; cat $W/res303-$k$r.txt | cut -c1-200; done
done
echo "serial PANIC/ASSERT: $(P "grep -ac 'PANIC\|ASSERT' $SER")"
undo "t303q done"; echo T303QEND
