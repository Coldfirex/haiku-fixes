# t330.sh: VM 108 (x86_64, stock 3596): checkfs message (981e5b73e0, on #1959 v4): one test package = stock 3596 +
# kernel of main f3caf70166 (385cee55) + bfs.fix4.inj4 (TEST ONLY injection) + disk_systems/bfs from b330 (ds.msg); tt330.
# Own snapshot nvmm330-claude, rollback + delete after, key checked.
S=$SCRATCH; W=$S/lapn/b330; C=$SCRATCH0/t15585/COORDINATION.md; SN=nvmm330-claude
P() { timeout ${T:-120} ssh -i $HOME/.ssh/proxmox_root_ed25519 -o IdentitiesOnly=yes -o ConnectTimeout=10 root@HOST "$1" < /dev/null; }
V() { timeout ${T:-30} sh $S/vm8.sh "$1" < /dev/null 2>/dev/null; }; Vin() { timeout 180 sh $S/vm8.sh "$1" 2>/dev/null; }
upw() { for i in $(seq 1 ${1:-40}); do sleep 5; [ "$(V 'echo up')" = up ] && return 0; done; return 1; }
rel() { echo "- $(date '+%F %H:%M') nvmm-audit (alan-be): VM 108 RELEASED: $1" >> $C; }
cfgmd5() { P "awk '/^\\[/{exit} {print}' /etc/pve/qemu-server/108.conf | grep -vE '^(meta|vmgenid|parent):' | md5sum | cut -c1-8"; }
undo() { echo "== $(date +%T) rollback ($1)"; T=300 P "qm stop 108 > /dev/null 2>&1; qm rollback 108 $SN && qm delsnapshot 108 $SN && qm start 108" | tail -2; upw 40
 k=$(V 'md5sum /boot/system/kernel_x86_64 | cut -c1-8'); ak=$(V 'md5sum < ~/config/settings/ssh/authorized_keys | cut -c1-8'); ns=$(P 'qm listsnapshot 108' | grep -c $SN); c1=$(cfgmd5)
 echo "after rollback: kernel $k (want b661f318), key ${ak:-MISSING} (want 38d6f914), snapshot left $ns, config $c1 (was $cfg0)"
 [ "$k" = b661f318 ] && [ "$ak" = 38d6f914 ] && [ "$ns" = 0 ] && [ "$c1" = "$cfg0" ] && rel "rolled back to stock 3596 (kernel b661f318), config as before, snapshot $SN deleted, key $ak, running. t330 done ($1); ~/b330 kept until the 32-bit run, then removed." || echo "ROLLBACK CHECK FAILED, not released"; }
[ "$(V 'md5sum /boot/system/kernel_x86_64 | cut -c1-8')" = b661f318 ] || { echo "NOT STOCK, stop"; exit 1; }; [ "$(V 'ps | grep -c "[j]am"')" = 0 ] || { echo "JAM RUNNING, stop"; exit 1; }
P 'qm listsnapshot 108' | grep -v "pre-base-update-claude\|current" | grep -q '\->' && { echo "OTHER SNAPSHOT, stop"; exit 1; }; cfg0=$(cfgmd5)
echo "- $(date '+%F %H:%M') nvmm-audit (alan-be): VM 108 (booked by me) t330 starts: own snapshot $SN, 1 test package (kernel 385cee55 + injected bfs + new disk_systems/bfs), rollback after." >> $C
V sync; T=300 P "qm shutdown 108 --timeout 120 > /dev/null 2>&1; qm snapshot 108 $SN --description 'nvmm-audit (alan-be) t330 checkfs message; delete after' > /dev/null 2>&1; qm listsnapshot 108" | grep -q $SN || { echo "NO SNAPSHOT"; P 'qm start 108'; rel "t330 stopped before any change."; exit 1; }
P 'qm start 108' > /dev/null; upw 40 || { undo "not up"; exit 1; }
BAD=; V 'mkdir -p ~/b330/t'; for f in kernel_x86_64 bfs.fix4.inj4 symcheck.sh idxdmg.pl tt330.sh; do rm -f $W/.cp; case $f in *.sh|*.pl) tr -d '\r' < $W/$f > $W/.cp;; *) cp $W/$f $W/.cp;; esac; Vin "cat > ~/b330/t/$f" < $W/.cp; l=$(md5sum < $W/.cp | cut -c1-8); r=$(V "md5sum < ~/b330/t/$f | cut -c1-8"); echo "copy $f: $l $r"; [ "$l" = "$r" ] || BAD=1; done; rm -f $W/.cp
s=$(V "bash ~/b330/t/symcheck.sh ~/b330/t/bfs.fix4.inj4 ~/b330/t/kernel_x86_64"); echo "sym: $(echo $s | tr '\n' ' ')"; echo "$s" | grep -q SYMOK || BAD=1
[ -n "$BAD" ] && { undo "copy or symbols failed"; exit 1; }
T=900 V 'cd ~/b330/t; H=$(ls /boot/system/packages/haiku-r1*3596*x86_64.hpkg); rm -rf d; mkdir d; package extract -C d $H && ls d/add-ons/disk_systems/bfs > /dev/null && cp kernel_x86_64 d/kernel_x86_64 && cp bfs.fix4.inj4 d/add-ons/kernel/file_systems/bfs && cp ~/b330/out/ds.msg d/add-ons/disk_systems/bfs && sed -i "s/^\(version[[:space:]].*\)-[0-9]*$/\1-9833/" d/.PackageInfo && package create -C d haiku-t330.hpkg > /dev/null 2>&1; rm -rf d; ls haiku-t330.hpkg' | grep -q hpkg || { undo "package failed"; exit 1; }
T=300 V "pkgman install -y ~/b330/t/haiku-t330.hpkg 2>&1 | tail -1; sync"; P "qm shutdown 108 --timeout 120 > /dev/null 2>&1 || qm stop 108; qm start 108" > /dev/null; upw 40 || { undo "not up after install"; exit 1; }
v=$(V 'for f in kernel_x86_64:/boot/system/kernel_x86_64 bfs.fix4.inj4:/boot/system/add-ons/kernel/file_systems/bfs ../out/ds.msg:/boot/system/add-ons/disk_systems/bfs; do b=${f%%:*}; l=${f#*:}; [ "$(md5sum < ~/b330/t/$b)" = "$(md5sum < $l)" ] && echo "LOADED $b $(md5sum < $l | cut -c1-8)" || echo "MISMATCH $b"; done; strings /boot/system/add-ons/disk_systems/bfs | grep -c "could not be completed"'); echo "$v"
[ "$(echo "$v" | grep -c ^LOADED)" = 3 ] || { undo "not loaded"; exit 1; }
T=1500 V 'bash ~/b330/t/tt330.sh fix4msg kernel_x86_64; cat ~/b330/t/res330-fix4msg/out.txt' > $W/res330-fix4msg.txt; tail -3 $W/res330-fix4msg.txt
grep -a "^== \|exit\|could not be completed\|not known\|not repaired\|could not be rebuilt\|lack some\|Repairing failed\|PANIC lines" $W/res330-fix4msg.txt
undo "tt330 run"; echo T330END
