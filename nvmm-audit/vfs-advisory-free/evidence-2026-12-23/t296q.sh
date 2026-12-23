# t296q.sh: VM 108 stock 3596: repeat the laptop KDL conditions. tt292 (stress-ng hdd/revio/filerace/dentry on a 4 GiB
# scratch, checkfs under load) 3 rounds on the stock kernel+bfs; after each: unmount busy?; then reboot; serial watched for the assert.
S=$SCRATCH; W=$S/lapn/b294; C=$SCRATCH0/t15585/COORDINATION.md; VM=108; ACC=vm8.sh; SN=nvmm296q-claude; K0=b661f318
IMG=/nonexistent-296qa; CFG=/nonexistent-296qb; SER=/tmp/nvmm296q-ser$VM.log
P() { timeout ${T:-120} ssh -i $HOME/.ssh/proxmox_root_ed25519 -o IdentitiesOnly=yes -o ConnectTimeout=10 root@HOST "$1" < /dev/null; }
V() { timeout ${T:-30} sh $S/$ACC "$1" < /dev/null 2>/dev/null; }; Vin() { timeout 180 sh $S/$ACC "$1" 2>/dev/null; }
rel() { echo "- $(date "+%F %H:%M") nvmm-audit (alan-be): VM $VM RELEASED: $1" >> $C; }
cfgmd5() { P "awk '/^\\[/{exit} {print}' /etc/pve/qemu-server/$VM.conf | grep -vE '^(meta|vmgenid|parent):' | md5sum | cut -c1-8"; }
MAC=$(P "qm config $VM | sed -n 's/^net0: virtio=\([0-9A-Fa-f:]*\),.*/\1/p'" | tr A-F a-f)
isvm() { m=$(V "ifconfig 2>/dev/null | grep -io 'address: [0-9a-f:]\{17\}' | head -1" | grep -io "[0-9a-f:]\{17\}" | tr A-F a-f); [ -n "$MAC" ] && [ "$m" = "$MAC" ]; }
waitup() { sleep 45; for i in $(seq 1 60); do u=$(V 'uptime'); [ -n "$u" ] && return 0; sleep 10; done; return 1; }
undo() { echo "== $(date +%T) rollback ($1)"; T=300 P "qm stop $VM 2>&1 | tail -1; qm rollback $VM $SN 2>&1 | tail -1; qm delsnapshot $VM $SN 2>&1 | tail -1; rm -f $IMG $CFG; qm start $VM 2>&1 | tail -1"
 P "tail -c 2000000 $SER" | tr -d '\r' > $W/serial-t296q.txt; P "rm -f $SER"
 waitup; k2=$(V "md5sum /boot/system/kernel_x86_64 | cut -c1-8"); n=$(P "qm listsnapshot $VM" | grep -c $SN); cfg2=$(cfgmd5); sf=$(P "ls $SER $IMG $CFG 2>/dev/null | wc -l"); st=$(P "qm status $VM")
 echo "after rollback: kernel $k2 (want $K0), snapshot left $n, config $cfg2 (want $cfg0), files left $sf, $st"
 ak=$(V "md5sum < ~/config/settings/ssh/authorized_keys | cut -c1-8"); echo "key file after rollback: ${ak:-MISSING} (want 38d6f914)"
 [ "$k2" = $K0 ] && [ "$ak" = 38d6f914 ] && [ "$n" = 0 ] && [ "$cfg2" = "$cfg0" ] && [ "$sf" = 0 ] && rel "rolled back to stock 3596 (kernel $K0), config as before, snapshot $SN deleted, serial log removed, running. $1" || echo "ROLLBACK CHECK FAILED, not released"; }
P "qm listsnapshot $VM" | grep -v "current\|pre-base-update-claude" | grep -q '\->' && { echo "OTHER SNAPSHOT, stop"; exit 1; }
A0=$(P "qm config $VM | sed -n 's/^args: //p'"); case "$A0" in *nvmtest*) ;; *) echo "UNEXPECTED ARGS, stop"; exit 1;; esac; case "$A0" in *" -serial "*|*blkdebug*) echo "ARGS ALREADY CHANGED, stop"; exit 1;; esac
[ "$(V 'md5sum /boot/system/kernel_x86_64 | cut -c1-8')" = $K0 ] || { echo "NOT STOCK, stop"; exit 1; }; cfg0=$(cfgmd5)
echo "- $(date '+%F %H:%M') nvmm-audit (alan-be): VM 108 BOOKED about 50 min (checked: released by me 15:2x, stock 3596): t296q, repeat of the laptop vfs assert conditions (stress-ng on the 4 GiB scratch, stock kernel, then reboot), own snapshot $SN, serial log, rollback after." >> $C
T=200 P "qm shutdown $VM --timeout 120 2>&1 | tail -1; qm stop $VM 2>/dev/null"; P "qm snapshot $VM $SN --description 'nvmm-audit (alan-be) t296q; delete after'"; P "qm listsnapshot $VM" | grep -q $SN || { echo "NO SNAPSHOT"; P "qm start $VM"; rel "t296q stopped before any change."; exit 1; }
P "rm -f $SER; qm set $VM --args '$A0 -chardev file,id=ser296,path=$SER,append=on -serial chardev:ser296' 2>&1 | tail -1; qm start $VM 2>&1 | tail -1"
waitup && isvm || { echo "NOT UP"; undo "t296q: not up"; exit 1; }
V 'mkdir -p ~/b296'; tr -d '\r' < $S/lapn/b290/tt292.sh | sed 's#~/b290#~/b296#g' | Vin 'cat > ~/b296/tt292.sh'
for r in 1 2 3; do echo "== $(date +%T) round $r"; V "(nohup sh ~/b296/tt292.sh r$r kernel_x86_64 > /dev/null 2>&1 &)"; miss=0
 for i in $(seq 1 60); do sleep 20; o=$(T=40 V "cat ~/b296/res292-r$r/out.txt; echo __ALIVE__"); case "$o" in *__ALIVE__*) miss=0; echo "$o" | grep -v __ALIVE__ > $W/res296-r$r.txt;; *) miss=$((miss+1)); [ $miss -ge 6 ] && { echo "VM SILENT: serial $(P "grep -a 'PANIC\|ASSERT' $SER | tail -2")"; break 2; };; esac; grep -q TT292END $W/res296-r$r.txt && break; done
 grep -a 'stress-ng:\|checks under\|repair after\|after remount\|unmount\|mount:\|syslog' $W/res296-r$r.txt | cut -c1-200
 echo "  leftover: $(V 'mount | grep -c /mnt; ps | grep -c "[s]tress-ng"')"
done
echo "== $(date +%T) reboot"; V '(sleep 1; shutdown -r) > /dev/null 2>&1 &'; sleep 30; waitup && echo "came back" || echo "NOT BACK"
echo "serial assert/panic lines: $(P "grep -ac 'PANIC\|ASSERT' $SER")"; P "grep -a -A12 'PANIC\|ASSERT' $SER | head -30"
undo "t296q done"; echo T296QEND
