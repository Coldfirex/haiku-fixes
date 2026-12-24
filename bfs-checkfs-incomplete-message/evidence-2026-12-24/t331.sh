# t331.sh: VM 109 x86_gcc2h (3596): checkfs message (a568c2267b on #1959 v4), b331x builds: one package = kernel_x86 of
# f3caf70166 + bfs.fix4.inj4 (TEST ONLY) + disk_systems/bfs (ds.msg); tt330. Own snapshot, serial log, rollback after.
S=$SCRATCH; W=$S/lapn/b330; C=$SCRATCH0/t15585/COORDINATION.md; VM=109; ACC=v109.sh; SN=nvmm331-claude; K0=0433ef4d
IMG=/nonexistent-331a; CFG=/nonexistent-331b; SER=/tmp/nvmm331-ser$VM.log
P() { timeout ${T:-120} ssh -i $HOME/.ssh/proxmox_root_ed25519 -o IdentitiesOnly=yes -o ConnectTimeout=10 root@HOST "$1" < /dev/null; }
V() { timeout ${T:-30} sh $S/$ACC "$1" < /dev/null 2>/dev/null; }; Vin() { timeout 180 sh $S/$ACC "$1" 2>/dev/null; }
rel() { echo "- $(date "+%F %H:%M") nvmm-audit (alan-be): VM $VM RELEASED: $1" >> $C; }
cfgmd5() { P "awk '/^\\[/{exit} {print}' /etc/pve/qemu-server/$VM.conf | grep -vE '^(meta|vmgenid|parent):' | md5sum | cut -c1-8"; }
MAC=$(P "qm config $VM | sed -n 's/^net0: virtio=\([0-9A-Fa-f:]*\),.*/\1/p'" | tr A-F a-f)
isvm() { m=$(V "ifconfig 2>/dev/null | grep -io 'address: [0-9a-f:]\{17\}' | head -1" | grep -io "[0-9a-f:]\{17\}" | tr A-F a-f); [ -n "$MAC" ] && [ "$m" = "$MAC" ]; }
waitup() { sleep 45; for i in $(seq 1 60); do u=$(V 'uptime'); [ -n "$u" ] && return 0; sleep 10; done; return 1; }
undo() { echo "== $(date +%T) rollback ($1)"; T=300 P "qm stop $VM 2>&1 | tail -1; qm rollback $VM $SN 2>&1 | tail -1; qm delsnapshot $VM $SN 2>&1 | tail -1; rm -f $IMG $CFG; qm start $VM 2>&1 | tail -1"
 P "tail -c 2000000 $SER" | tr -d '\r' > $W/serial-t331.txt; P "rm -f $SER"
 waitup; k2=$(V "md5sum /boot/system/kernel_x86 | cut -c1-8"); n=$(P "qm listsnapshot $VM" | grep -c $SN); cfg2=$(cfgmd5); sf=$(P "ls $SER $IMG $CFG 2>/dev/null | wc -l"); st=$(P "qm status $VM")
 echo "after rollback: kernel $k2 (want $K0), snapshot left $n, config $cfg2 (want $cfg0), files left $sf, $st"
 ak=$(V "md5sum < ~/config/settings/ssh/authorized_keys | cut -c1-8"); echo "key file after rollback: ${ak:-MISSING} (want 38d6f914)"
 [ "$k2" = $K0 ] && [ "$ak" = 38d6f914 ] && [ "$n" = 0 ] && [ "$cfg2" = "$cfg0" ] && [ "$sf" = 0 ] && rel "rolled back to stock 3596 (kernel $K0), config as before, snapshot $SN deleted, serial log removed, running. $1" || echo "ROLLBACK CHECK FAILED, not released"; }
P "qm listsnapshot $VM" | grep -v "current\|pre-base-update-claude" | grep -q '\->' && { echo "OTHER SNAPSHOT, stop"; exit 1; }
P "qm config $VM" | grep -q "^args:" && { echo "ARGS SET, stop"; exit 1; }
[ "$(V 'md5sum /boot/system/kernel_x86 | cut -c1-8')" = $K0 ] || { echo "NOT STOCK, stop"; exit 1; }; cfg0=$(cfgmd5)
V 'mkdir -p ~/b331'; for f in tt330.sh symcheck.sh idxdmg.pl; do tr -d '\r' < $W/$f > $W/.cp; Vin "cat > ~/b331/$f" < $W/.cp; [ "$(md5sum < $W/.cp | cut -c1-8)" = "$(V "md5sum < ~/b331/$f | cut -c1-8")" ] || { echo "COPY FAILED $f"; exit 1; }; done; rm -f $W/.cp; echo "copied"
s=$(V "bash ~/b331/symcheck.sh ~/b331/out/bfs.fix4.inj4 ~/b331/out/kernel_x86"); echo "sym: $s" | tr '\n' ' '; echo; echo "$s" | grep -q SYMOK || { echo "symbols missing, stop"; exit 1; }
echo "- $(date '+%F %H:%M') nvmm-audit (alan-be): VM 109 BOOKED about 40 min (agreed with bfs-reset, who queues behind the t331 RELEASED line): t331 starts: own snapshot $SN, 1 test package (kernel_x86 + injected bfs + new disk_systems/bfs), rollback after." >> $C
T=200 P "qm shutdown $VM --timeout 120 2>&1 | tail -1; qm stop $VM 2>/dev/null"; P "qm snapshot $VM $SN --description 'nvmm-audit (alan-be) t331 checkfs message 32-bit; delete after'"; P "qm listsnapshot $VM" | grep -q $SN || { echo "NO SNAPSHOT"; P "qm start $VM"; rel "t331 stopped before any change."; exit 1; }
P "rm -f $SER; qm set $VM --args '-chardev file,id=ser331,path=$SER,append=on -serial chardev:ser331' 2>&1 | tail -1; qm start $VM 2>&1 | tail -1"
waitup || { undo "t331 did not come up"; exit 1; }; isvm || { undo "t331 MAC mismatch"; exit 1; }
T=900 V "cd ~/b331; H=\$(ls /boot/system/packages/haiku-r1*3596*x86_gcc2.hpkg); rm -rf d; mkdir d; package extract -C d \$H && ls d/add-ons/disk_systems/bfs > /dev/null && cp out/kernel_x86 d/kernel_x86 && cp out/bfs.fix4.inj4 d/add-ons/kernel/file_systems/bfs && cp out/ds.msg d/add-ons/disk_systems/bfs && sed -i \"s/^\\(version[[:space:]].*\\)-[0-9]*\\\$/\\1-9731/\" d/.PackageInfo && package create -C d haiku-t331.hpkg > /dev/null 2>&1; rm -rf d; ls haiku-t331.hpkg | wc -l" | grep -q 1 || { undo "t331 package failed"; exit 1; }
T=300 V "pkgman install -y ~/b331/haiku-t331.hpkg 2>&1 | tail -1; sync"; V "(nohup sleep 999998 > /dev/null 2>&1 &)" > /dev/null
T=200 P "qm shutdown $VM --timeout 120 2>&1 | tail -1; qm stop $VM 2>/dev/null; sleep 3; qm start $VM 2>&1 | tail -1"; waitup || { undo "t331 not up after install"; exit 1; }
[ "$(V 'ps | grep -c "[b]in/sleep 999998"')" = 0 ] || { undo "t331 did not reboot"; exit 1; }
v=$(V 'for f in kernel_x86:/boot/system/kernel_x86 bfs.fix4.inj4:/boot/system/add-ons/kernel/file_systems/bfs ds.msg:/boot/system/add-ons/disk_systems/bfs; do b=${f%%:*}; l=${f#*:}; [ "$(md5sum < ~/b331/out/$b)" = "$(md5sum < $l)" ] && echo "LOADED $b $(md5sum < $l | cut -c1-8)" || echo "MISMATCH $b"; done'); echo "$v"
if [ "$(echo "$v" | grep -c ^LOADED)" = 3 ]; then
 echo "== $(date +%T) tt330"; V "(nohup sh ~/b331/tt330.sh fix4msg32 kernel_x86 > /dev/null 2>&1 &)"; miss=0
 for i in $(seq 1 90); do sleep 20; o=$(T=40 V "cat ~/b331/res330-fix4msg32/out.txt; echo __ALIVE__"); case "$o" in *__ALIVE__*) miss=0; echo "$o" | grep -v __ALIVE__ > $W/res331-fix4msg32.txt;; *) miss=$((miss+1)); [ $miss -ge 6 ] && { echo "VM SILENT: serial PANIC $(P "grep -ac 'PANIC\|ASSERT' $SER")"; break; };; esac; grep -q TT330END $W/res331-fix4msg32.txt && break; done
 grep -a "^== \|exit\|could not be completed\|not known\|not repaired\|could not be rebuilt\|lack some\|Repairing failed\|PANIC lines\|TT330END" $W/res331-fix4msg32.txt
fi
echo "serial PANIC/ASSERT: $(P "grep -ac 'PANIC\|ASSERT' $SER")"
undo "t331 done; ~/b331 removed"; V 'rm -rf ~/b331'; echo T331END
