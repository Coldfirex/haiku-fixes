# t290.sh: VM 109 32-bit (3092): bfs-check-incomplete-repair. Built already (b290x.sh: ~/b290/out, main fe316a2968).
# Variants main.inj, fix.inj, fix (kernel_x86 of main each time); tt290.sh per variant. Own snapshot, serial log, rollback after.
S=$SCRATCH; W=$S/lapn/b290; C=$SCRATCH0/t15585/COORDINATION.md; VM=109; ACC=v109.sh; SN=nvmm290-claude; K0=b4583a43
IMG=/nonexistent-290a; CFG=/nonexistent-290b; SER=/tmp/nvmm290-ser$VM.log
P() { timeout ${T:-120} ssh -i $HOME/.ssh/proxmox_root_ed25519 -o IdentitiesOnly=yes -o ConnectTimeout=10 root@HOST "$1" < /dev/null; }
V() { timeout ${T:-30} sh $S/$ACC "$1" < /dev/null 2>/dev/null; }; Vin() { timeout 180 sh $S/$ACC "$1" 2>/dev/null; }
rel() { echo "- $(date "+%F %H:%M") nvmm-audit (alan-be): VM $VM RELEASED: $1" >> $C; }
cfgmd5() { P "awk '/^\\[/{exit} {print}' /etc/pve/qemu-server/$VM.conf | grep -vE '^(meta|vmgenid|parent):' | md5sum | cut -c1-8"; }
MAC=$(P "qm config $VM | sed -n 's/^net0: virtio=\([0-9A-Fa-f:]*\),.*/\1/p'" | tr A-F a-f)
isvm() { m=$(V "ifconfig 2>/dev/null | grep -io 'address: [0-9a-f:]\{17\}' | head -1" | grep -io "[0-9a-f:]\{17\}" | tr A-F a-f); [ -n "$MAC" ] && [ "$m" = "$MAC" ]; }
waitup() { sleep 45; for i in $(seq 1 60); do u=$(V 'uptime'); [ -n "$u" ] && return 0; sleep 10; done; return 1; }
undo() { echo "== $(date +%T) rollback ($1)"; T=300 P "qm stop $VM 2>&1 | tail -1; qm rollback $VM $SN 2>&1 | tail -1; qm delsnapshot $VM $SN 2>&1 | tail -1; rm -f $IMG $CFG; qm start $VM 2>&1 | tail -1"
 P "tail -c 2000000 $SER" | tr -d '\r' > $W/serial-t290.txt; P "rm -f $SER"
 waitup; k2=$(V "md5sum /boot/system/kernel_x86 | cut -c1-8"); n=$(P "qm listsnapshot $VM" | grep -c $SN); cfg2=$(cfgmd5); sf=$(P "ls $SER $IMG $CFG 2>/dev/null | wc -l"); st=$(P "qm status $VM")
 echo "after rollback: kernel $k2 (want $K0), snapshot left $n, config $cfg2 (want $cfg0), files left $sf, $st"
 [ "$k2" = $K0 ] && [ "$n" = 0 ] && [ "$cfg2" = "$cfg0" ] && [ "$sf" = 0 ] && rel "rolled back to stock 3092 (kernel $K0), config as before, snapshot $SN deleted, serial log removed, running. $1" || echo "ROLLBACK CHECK FAILED, not released"; }
P "qm listsnapshot $VM" | grep -v "current\|pre-base-update-claude" | grep -q '\->' && { echo "OTHER SNAPSHOT, stop"; exit 1; }
P "qm config $VM" | grep -q "^args:" && { echo "ARGS SET, stop"; exit 1; }
[ "$(V 'md5sum /boot/system/kernel_x86 | cut -c1-8')" = $K0 ] || { echo "NOT STOCK, stop"; exit 1; }; cfg0=$(cfgmd5)
V 'mkdir -p ~/b290'; for f in tt290.sh symcheck.sh idxdmg.pl; do tr -d '\r' < $W/$f > $W/.cp; Vin "cat > ~/b290/$f" < $W/.cp; [ "$(md5sum < $W/.cp | cut -c1-8)" = "$(V "md5sum < ~/b290/$f | cut -c1-8")" ] || { echo "COPY FAILED $f"; exit 1; }; done; echo "copied"
for k in main.inj fix.inj fix; do s=$(V "bash ~/b290/symcheck.sh ~/b290/out/bfs.$k ~/b290/out/kernel_x86"); echo "sym bfs.$k: $s" | tr '\n' ' '; echo; echo "$s" | grep -q SYMOK || { echo "symbols missing, stop"; exit 1; }; done
echo "- $(date '+%F %H:%M') nvmm-audit (alan-be): VM 109 (still booked by me) t290 starts: own snapshot $SN, 3 test packages (kernel + bfs of main fe316a2968 / fix / injected), rollback after, done before 15:00." >> $C
T=200 P "qm shutdown $VM --timeout 120 2>&1 | tail -1; qm stop $VM 2>/dev/null"; P "qm snapshot $VM $SN --description 'nvmm-audit (alan-be) t290 bfs-check-incomplete-repair 32-bit; delete after'"; P "qm listsnapshot $VM" | grep -q $SN || { echo "NO SNAPSHOT"; P "qm start $VM"; rel "t290 stopped before any change."; exit 1; }
P "rm -f $SER; qm set $VM --args '-chardev file,id=ser290,path=$SER,append=on -serial chardev:ser290' 2>&1 | tail -1; qm start $VM 2>&1 | tail -1"
waitup || { echo "did not come up"; undo "did not come up"; exit 1; }; isvm || { echo "MAC MISMATCH"; undo "MAC mismatch"; exit 1; }
n=0; for k in main.inj fix.inj fix; do n=$((n+1))
 T=900 V "cd ~/b290; H=\$(ls /boot/system/packages/haiku-r1*3092*x86_gcc2.hpkg); rm -rf d; mkdir d; package extract -C d \$H && cp out/kernel_x86 d/kernel_x86 && cp out/bfs.$k d/add-ons/kernel/file_systems/bfs && sed -i \"s/^\\(version[[:space:]].*\\)-[0-9]*\\\$/\\1-978$n/\" d/.PackageInfo && package create -C d haiku-$k.hpkg > /dev/null 2>&1; rm -rf d; ls haiku-$k.hpkg | wc -l" | grep -q 1 || { echo "PACKAGE $k FAILED"; break; }
 T=300 V "pkgman install -y ~/b290/haiku-$k.hpkg 2>&1 | tail -1; sync"; V "(nohup sleep 999998 > /dev/null 2>&1 &)" > /dev/null
 T=200 P "qm shutdown $VM --timeout 120 2>&1 | tail -1; qm stop $VM 2>/dev/null; sleep 3; qm start $VM 2>&1 | tail -1"; waitup || { echo "NOT UP after install $k"; break; }
 [ "$(V 'ps | grep -c "[b]in/sleep 999998"')" = 0 ] || { echo "DID NOT REBOOT"; break; }
 v=$(V "[ \"\$(md5sum < ~/b290/out/kernel_x86)\" = \"\$(md5sum < /boot/system/kernel_x86)\" ] && [ \"\$(md5sum < ~/b290/out/bfs.$k)\" = \"\$(md5sum < /boot/system/add-ons/kernel/file_systems/bfs)\" ] && echo LOADED kernel \$(md5sum < /boot/system/kernel_x86 | cut -c1-8) bfs \$(md5sum < /boot/system/add-ons/kernel/file_systems/bfs | cut -c1-8)"); echo "$k: ${v:-MISMATCH}"; [ -n "$v" ] || break
 echo "== $(date +%T) tt290 $k"; V "(nohup sh ~/b290/tt290.sh $k > /dev/null 2>&1 &)"; miss=0
 for i in $(seq 1 90); do sleep 20; o=$(T=40 V "cat ~/b290/res-$k/out.txt; echo __ALIVE__"); case "$o" in *__ALIVE__*) miss=0; echo "$o" | grep -v __ALIVE__ > $W/res109-$k.txt;; *) miss=$((miss+1)); [ $miss -ge 6 ] && { echo "VM SILENT in $k: serial PANIC $(P "grep -ac 'PANIC\|ASSERT' $SER")"; break 2; };; esac; grep -q TT290END $W/res109-$k.txt && break; done
 cat $W/res109-$k.txt | cut -c1-220
done
echo "serial PANIC/ASSERT: $(P "grep -ac 'PANIC\|ASSERT' $SER")"
undo "t290 done"; echo T290END
