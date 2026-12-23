# t300q.sh: VM 108: catch the intermittent busy unmount (tt292b, main kernel + bfs main, up to 4 rounds, fdinfo when busy).
S=$SCRATCH; W=$S/lapn/b294; C=$SCRATCH0/t15585/COORDINATION.md; VM=108; ACC=vm8.sh; SN=nvmm300q-claude; K0=b661f318
IMG=/nonexistent-300qa; CFG=/nonexistent-300qb; SER=/tmp/nvmm300q-ser$VM.log
P() { timeout ${T:-120} ssh -i $HOME/.ssh/proxmox_root_ed25519 -o IdentitiesOnly=yes -o ConnectTimeout=10 root@HOST "$1" < /dev/null; }
V() { timeout ${T:-30} sh $S/$ACC "$1" < /dev/null 2>/dev/null; }; Vin() { timeout 180 sh $S/$ACC "$1" 2>/dev/null; }
rel() { echo "- $(date "+%F %H:%M") nvmm-audit (alan-be): VM $VM RELEASED: $1" >> $C; }
cfgmd5() { P "awk '/^\\[/{exit} {print}' /etc/pve/qemu-server/$VM.conf | grep -vE '^(meta|vmgenid|parent):' | md5sum | cut -c1-8"; }
MAC=$(P "qm config $VM | sed -n 's/^net0: virtio=\([0-9A-Fa-f:]*\),.*/\1/p'" | tr A-F a-f)
isvm() { m=$(V "ifconfig 2>/dev/null | grep -io 'address: [0-9a-f:]\{17\}' | head -1" | grep -io "[0-9a-f:]\{17\}" | tr A-F a-f); [ -n "$MAC" ] && [ "$m" = "$MAC" ]; }
waitup() { sleep 45; for i in $(seq 1 60); do u=$(V 'uptime'); [ -n "$u" ] && return 0; sleep 10; done; return 1; }
undo() { echo "== $(date +%T) rollback ($1)"; T=300 P "qm stop $VM 2>&1 | tail -1; qm rollback $VM $SN 2>&1 | tail -1; qm delsnapshot $VM $SN 2>&1 | tail -1; rm -f $IMG $CFG; qm start $VM 2>&1 | tail -1"
 P "tail -c 2000000 $SER" | tr -d '\r' > $W/serial-t300q.txt; P "rm -f $SER"
 waitup; k2=$(V "md5sum /boot/system/kernel_x86_64 | cut -c1-8"); n=$(P "qm listsnapshot $VM" | grep -c $SN); cfg2=$(cfgmd5); sf=$(P "ls $SER $IMG $CFG 2>/dev/null | wc -l"); st=$(P "qm status $VM")
 echo "after rollback: kernel $k2 (want $K0), snapshot left $n, config $cfg2 (want $cfg0), files left $sf, $st"
 ak=$(V "md5sum < ~/config/settings/ssh/authorized_keys | cut -c1-8"); echo "key file after rollback: ${ak:-MISSING} (want 38d6f914)"
 [ "$k2" = $K0 ] && [ "$ak" = 38d6f914 ] && [ "$n" = 0 ] && [ "$cfg2" = "$cfg0" ] && [ "$sf" = 0 ] && rel "rolled back to stock 3596 (kernel $K0), config as before, snapshot $SN deleted, serial log removed, running. $1" || echo "ROLLBACK CHECK FAILED, not released"; }
P "qm listsnapshot $VM" | grep -v "current\|pre-base-update-claude" | grep -q '\->' && { echo "OTHER SNAPSHOT, stop"; exit 1; }
A0=$(P "qm config $VM | sed -n 's/^args: //p'"); case "$A0" in *nvmtest*) ;; *) echo "UNEXPECTED ARGS, stop"; exit 1;; esac; case "$A0" in *" -serial "*|*blkdebug*) echo "ARGS ALREADY CHANGED, stop"; exit 1;; esac
[ "$(V 'md5sum /boot/system/kernel_x86_64 | cut -c1-8')" = $K0 ] || { echo "NOT STOCK, stop"; exit 1; }; cfg0=$(cfgmd5)
echo "- $(date '+%F %H:%M') nvmm-audit (alan-be): VM 108 BOOKED about 1 h 15 min (checked: released by me 15:39, stock 3596): t300q, repeat of the laptop vfs assert conditions (stress-ng on the 4 GiB scratch, main kernel + bfs fix2 then main, reboot after each), own snapshot $SN, serial log, rollback after." >> $C
T=200 P "qm shutdown $VM --timeout 120 2>&1 | tail -1; qm stop $VM 2>/dev/null"; P "qm snapshot $VM $SN --description 'nvmm-audit (alan-be) t300q; delete after'"; P "qm listsnapshot $VM" | grep -q $SN || { echo "NO SNAPSHOT"; P "qm start $VM"; rel "t300q stopped before any change."; exit 1; }
P "rm -f $SER; qm set $VM --args '$A0 -chardev file,id=ser300,path=$SER,append=on -serial chardev:ser300' 2>&1 | tail -1; qm start $VM 2>&1 | tail -1"
waitup && isvm || { echo "NOT UP"; undo "t300q: not up"; exit 1; }
V "mkdir -p ~/b300/out"; tr -d "\r" < $W/tt292b.sh | Vin "cat > ~/b300/tt292.sh"
for f in kernel_x86_64 bfs.fix2 bfs.main; do Vin "cat > ~/b300/out/$f" < $S/lapn/b290/out64/$f; [ "$(md5sum < $S/lapn/b290/out64/$f | cut -c1-8)" = "$(V "md5sum < ~/b300/out/$f | cut -c1-8")" ] || { echo "COPY FAILED $f"; undo "copy failed"; exit 1; }; done; echo copied
n=0; for k in main; do n=$((n+1))
 T=900 V "cd ~/b300; H=\$(ls /boot/system/packages/haiku-r1*3596*x86_64.hpkg); rm -rf d; mkdir d; package extract -C d \$H && cp out/kernel_x86_64 d/kernel_x86_64 && cp out/bfs.$k d/add-ons/kernel/file_systems/bfs && sed -i \"s/^\\(version[[:space:]].*\\)-[0-9]*\\\$/\\1-974$n/\" d/.PackageInfo && package create -C d haiku-$k.hpkg > /dev/null 2>&1; rm -rf d; ls haiku-$k.hpkg | wc -l" | grep -q 1 || { echo "PACKAGE $k FAILED"; break; }
 T=300 V "pkgman install -y ~/b300/haiku-$k.hpkg 2>&1 | tail -1; sync"
 T=200 P "qm shutdown $VM --timeout 120 2>&1 | tail -1; qm stop $VM 2>/dev/null; sleep 3; qm start $VM 2>&1 | tail -1"; waitup || { echo "NOT UP after install $k"; break; }
 v=$(V "[ \"\$(md5sum < ~/b300/out/kernel_x86_64)\" = \"\$(md5sum < /boot/system/kernel_x86_64)\" ] && [ \"\$(md5sum < ~/b300/out/bfs.$k)\" = \"\$(md5sum < /boot/system/add-ons/kernel/file_systems/bfs)\" ] && echo LOADED \$(md5sum < /boot/system/add-ons/kernel/file_systems/bfs | cut -c1-8)"); echo "$k: ${v:-MISMATCH}"; [ -n "$v" ] || break
for r in 1 2 3 4; do echo "== $(date +%T) round $r"; V "(nohup sh ~/b300/tt292.sh r$r kernel_x86_64 > /dev/null 2>&1 &)"; miss=0
 for i in $(seq 1 45); do sleep 20; o=$(T=40 V "cat ~/b300/res292-r$r/out.txt; echo __ALIVE__"); case "$o" in *__ALIVE__*) miss=0; echo "$o" | grep -v __ALIVE__ > $W/res300-r$r.txt;; *) miss=$((miss+1)); [ $miss -ge 6 ] && { echo "VM SILENT: $(P "grep -a 'PANIC\|ASSERT' $SER | tail -2")"; break 2; };; esac; grep -q TT292END $W/res300-r$r.txt && break; done
 grep -a 'stress-ng:\|checks under\|repair after\|after remount\|BUSY\|fdinfo\|teams\|unmount\|STILL\|syslog' $W/res300-r$r.txt | cut -c1-500
 if grep -q 'BUSY after repair' $W/res300-r$r.txt; then echo "== $(date +%T) reboot"; V '(sleep 1; shutdown -r) > /dev/null 2>&1 &'; sleep 30; up=0; waitup && { up=1; echo "came back"; } || echo "NOT BACK"
  echo "serial assert/panic: $(P "grep -ac 'PANIC\|ASSERT' $SER")"; P "grep -a -A16 'PANIC\|ASSERT' $SER | head -24"; break; fi
done
done
undo "t300q done"; echo T300QEND
