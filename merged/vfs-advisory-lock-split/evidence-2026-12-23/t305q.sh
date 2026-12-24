# t305q.sh: VM 109 x86_gcc2h (stock 3596): vfs-advisory-lock-split A/B: kernel_x86 of main fe316a2968 without/with the lock
# fixes (b305x), tt303 x2 each (tests compiled with setarch x86 gcc). Own snapshot, rollback after.
S=$SCRATCH; W=$S/lapn/b294; C=$SCRATCH0/t15585/COORDINATION.md; VM=109; ACC=v109.sh; SN=nvmm305-claude; K0=0433ef4d
IMG=/nonexistent-305a; CFG=/nonexistent-305b; SER=/tmp/nvmm305-ser$VM.log
P() { timeout ${T:-120} ssh -i $HOME/.ssh/proxmox_root_ed25519 -o IdentitiesOnly=yes -o ConnectTimeout=10 root@HOST "$1" < /dev/null; }
V() { timeout ${T:-30} sh $S/$ACC "$1" < /dev/null 2>/dev/null; }; Vin() { timeout 180 sh $S/$ACC "$1" 2>/dev/null; }
rel() { echo "- $(date "+%F %H:%M") nvmm-audit (alan-be): VM $VM RELEASED: $1" >> $C; }
cfgmd5() { P "awk '/^\\[/{exit} {print}' /etc/pve/qemu-server/$VM.conf | grep -vE '^(meta|vmgenid|parent):' | md5sum | cut -c1-8"; }
MAC=$(P "qm config $VM | sed -n 's/^net0: virtio=\([0-9A-Fa-f:]*\),.*/\1/p'" | tr A-F a-f)
isvm() { m=$(V "ifconfig 2>/dev/null | grep -io 'address: [0-9a-f:]\{17\}' | head -1" | grep -io "[0-9a-f:]\{17\}" | tr A-F a-f); [ -n "$MAC" ] && [ "$m" = "$MAC" ]; }
waitup() { sleep 45; for i in $(seq 1 60); do u=$(V 'uptime'); [ -n "$u" ] && return 0; sleep 10; done; return 1; }
undo() { echo "== $(date +%T) rollback ($1)"; T=300 P "qm stop $VM 2>&1 | tail -1; qm rollback $VM $SN 2>&1 | tail -1; qm delsnapshot $VM $SN 2>&1 | tail -1; rm -f $IMG $CFG; qm start $VM 2>&1 | tail -1"
 P "tail -c 2000000 $SER" | tr -d '\r' > $W/serial-t305.txt; P "rm -f $SER"
 waitup; k2=$(V "md5sum /boot/system/kernel_x86 | cut -c1-8"); n=$(P "qm listsnapshot $VM" | grep -c $SN); cfg2=$(cfgmd5); sf=$(P "ls $SER $IMG $CFG 2>/dev/null | wc -l"); st=$(P "qm status $VM")
 echo "after rollback: kernel $k2 (want $K0), snapshot left $n, config $cfg2 (want $cfg0), files left $sf, $st"
 ak=$(V "md5sum < ~/config/settings/ssh/authorized_keys | cut -c1-8"); echo "key file after rollback: ${ak:-MISSING} (want 38d6f914)"
 [ "$k2" = $K0 ] && [ "$ak" = 38d6f914 ] && [ "$n" = 0 ] && [ "$cfg2" = "$cfg0" ] && [ "$sf" = 0 ] && rel "rolled back to stock 3596 (kernel $K0), config as before, snapshot $SN deleted, serial log removed, running. $1" || echo "ROLLBACK CHECK FAILED, not released"; }
P "qm listsnapshot $VM" | grep -v "current\|pre-base-update-claude" | grep -q '\->' && { echo "OTHER SNAPSHOT, stop"; exit 1; }
P "qm listsnapshot $VM" | grep -v "current\|pre-base-update-claude" | grep -q '\->' && { echo "OTHER SNAPSHOT, stop"; exit 1; }
P "qm config $VM" | grep -q "^args:" && { echo "ARGS SET, stop"; exit 1; }
[ "$(V 'md5sum /boot/system/kernel_x86 | cut -c1-8')" = $K0 ] || { echo "NOT STOCK, stop"; exit 1; }; cfg0=$(cfgmd5)
for k in base lk; do [ -n "$(V "ls ~/b305/out/kernel_x86.$k")" ] || { echo "NO KERNEL $k"; exit 1; }; done
V 'mkdir -p ~/b305/t'; for f in tt303.sh lockcases.c getlkrd.c; do tr -d '\r' < $W/$f > $W/.cp; Vin "cat > ~/b305/$f" < $W/.cp; [ "$(md5sum < $W/.cp | cut -c1-8)" = "$(V "md5sum < ~/b305/$f | cut -c1-8")" ] || { echo "COPY FAILED $f"; exit 1; }; done; rm -f $W/.cp
V 'cd ~/b305 && setarch x86 gcc -O1 -o lockcases lockcases.c && setarch x86 gcc -O1 -o getlkrd getlkrd.c && echo compiled'
echo "- $(date '+%F %H:%M') nvmm-audit (alan-be): VM 109 (booked by me) t305q starts: own snapshot $SN, 2 test packages (kernel_x86 of main fe316a2968 without / with the lock fixes), serial log, rollback after." >> $C
T=200 P "qm shutdown $VM --timeout 120 2>&1 | tail -1; qm stop $VM 2>/dev/null"; P "qm snapshot $VM $SN --description 'nvmm-audit (alan-be) t305q lock fixes 32-bit; delete after'"; P "qm listsnapshot $VM" | grep -q $SN || { echo "NO SNAPSHOT"; P "qm start $VM"; rel "t305q stopped before any change."; exit 1; }
P "rm -f $SER; qm set $VM --args '-chardev file,id=ser305,path=$SER,append=on -serial chardev:ser305' 2>&1 | tail -1; qm start $VM 2>&1 | tail -1"
waitup || { echo "did not come up"; undo "did not come up"; exit 1; }; isvm || { echo "MAC MISMATCH"; undo "MAC mismatch"; exit 1; }
n=0; for k in base lk; do n=$((n+1))
 T=900 V "cd ~/b305; H=\$(ls /boot/system/packages/haiku-r1*3596*x86_gcc2.hpkg); rm -rf d; mkdir d; package extract -C d \$H && cp out/kernel_x86.$k d/kernel_x86 && sed -i \"s/^\\(version[[:space:]].*\\)-[0-9]*\\\$/\\1-971$n/\" d/.PackageInfo && package create -C d haiku-$k.hpkg > /dev/null 2>&1; rm -rf d; ls haiku-$k.hpkg | wc -l" | grep -q 1 || { echo "PACKAGE $k FAILED"; break; }
 T=300 V "pkgman install -y ~/b305/haiku-$k.hpkg 2>&1 | tail -1; sync"; V "(nohup sleep 999998 > /dev/null 2>&1 &)" > /dev/null
 T=200 P "qm shutdown $VM --timeout 120 2>&1 | tail -1; qm stop $VM 2>/dev/null; sleep 3; qm start $VM 2>&1 | tail -1"; waitup || { echo "NOT UP after install $k"; break; }
 [ "$(V 'ps | grep -c "[b]in/sleep 999998"')" = 0 ] || { echo "DID NOT REBOOT"; break; }
 v=$(V "[ \"\$(md5sum < ~/b305/out/kernel_x86.$k)\" = \"\$(md5sum < /boot/system/kernel_x86)\" ] && echo LOADED kernel \$(md5sum < /boot/system/kernel_x86 | cut -c1-8)"); echo "$k: ${v:-MISMATCH}"; [ -n "$v" ] || break
 for r in 1 2; do V "(nohup sh ~/b305/tt303.sh $k$r > /dev/null 2>&1 &)"; for i in $(seq 1 24); do sleep 10; o=$(T=40 V "cat ~/b305/res303-$k$r/out.txt; echo __ALIVE__"); case "$o" in *__ALIVE__*) echo "$o" | grep -v __ALIVE__ > $W/res305-$k$r.txt;; esac; grep -q TT303END $W/res305-$k$r.txt && break; done
  echo "== $k round $r"; cut -c1-200 $W/res305-$k$r.txt; done
done
echo "serial PANIC/ASSERT: $(P "grep -ac 'PANIC\|ASSERT' $SER")"
undo "t305q done"; echo T305QEND
