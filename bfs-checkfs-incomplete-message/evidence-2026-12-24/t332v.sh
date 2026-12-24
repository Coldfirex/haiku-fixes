S=$SCRATCH; W=$S/lapn/b330; C=$SCRATCH0/t15585/COORDINATION.md; SN=nvmm332-claude; K0=b661f318; VMN=RenkuOS-64
VBM='"C:\Program Files\Oracle\VirtualBox\VBoxManage.exe"'; VDI='LOCAL'
H() { timeout ${T:-120} ssh -i $HOME/.ssh/claude_vbox_ed25519 -o IdentitiesOnly=yes -o ConnectTimeout=10 USER@HOST "$1" < /dev/null 2>&1 | tr -d '\r'; }
V() { timeout ${T:-30} sh $S/vbox.sh "$1" < /dev/null 2>/dev/null; }; Vin() { timeout 180 sh $S/vbox.sh "$1" 2>>$W/vin.err; echo "vin rc $? for $1" >> $W/vin.err; }
rel() { echo "- $(date "+%F %H:%M") nvmm-audit (alan-be): VBOX RELEASED: $1" >> $C; }
state() { H "$VBM showvminfo $VMN --machinereadable" | sed -n 's/^VMState="\(.*\)"/\1/p'; }
waitoff() { for i in $(seq 1 40); do [ "$(state)" = poweroff ] && return 0; sleep 5; done; return 1; }
waitup() { sleep 30; for i in $(seq 1 60); do [ -n "$(V uptime)" ] && return 0; sleep 10; done; return 1; }
pcut() { H "$VBM controlvm $VMN poweroff" > /dev/null; waitoff; sleep 2; H "$VBM startvm $VMN --type headless" | tail -1; }
undo() { echo "== $(date +%T) restore ($1)"; [ "$(state)" = running ] && { H "$VBM controlvm $VMN poweroff" > /dev/null; waitoff; }
 H "$VBM snapshot $VMN restore $SN" | tail -1; H "$VBM snapshot $VMN delete $SN" | tail -1
 H "$VBM startvm $VMN --type headless" | tail -1; waitup; k2=$(V "md5sum /boot/system/kernel_x86_64 | cut -c1-8"); ak=$(V "md5sum < ~/config/settings/ssh/authorized_keys | cut -c1-8"); ns=$(H "$VBM snapshot $VMN list" | grep -c $SN)
 echo "after restore: kernel $k2 (want $K0), key ${ak:-MISSING}, snapshot left $ns, $(state)"; [ "$k2" = $K0 ] && [ "$ak" = 2aa24685 ] && [ "$ns" = 0 ] && { V 'rm -rf ~/b332; sync'; rel "restored snapshot $SN (stock 3596, kernel $K0) and deleted it, key file $ak, ~/b332 removed, running. $1"; } || echo "RESTORE CHECK FAILED, not released"; }
[ "$(V 'md5sum /boot/system/kernel_x86_64 | cut -c1-8')" = $K0 ] || { echo "NOT STOCK, stop"; exit 1; }; [ "$(V 'ps | grep -c "[j]am"')" = 0 ] || { echo "JAM RUNNING, stop"; exit 1; }
H "$VBM snapshot $VMN list" | grep -q "UUID" && { echo "OTHER SNAPSHOT, stop"; exit 1; }
for f in kernel_x86_64 bfs.fix4.inj4 symcheck.sh idxdmg.pl tt330.sh; do rm -f $W/.cp; case $f in *.sh|*.pl) tr -d '\r' < $W/$f > $W/.cp;; *) cp $W/$f $W/.cp;; esac; Vin "cat > ~/b332/$f" < $W/.cp; [ "$(md5sum < $W/.cp | cut -c1-8)" = "$(V "md5sum < ~/b332/$f | cut -c1-8")" ] || { echo "COPY FAILED $f"; exit 1; }; done; rm -f $W/.cp; echo copied
s=$(V "bash ~/b332/symcheck.sh ~/b332/bfs.fix4.inj4 ~/b332/kernel_x86_64"); echo "sym: $(echo $s | tr '\n' ' ')"; echo "$s" | grep -q SYMOK || { echo "symbols missing, stop"; exit 1; }
echo "- $(date '+%F %H:%M') nvmm-audit (alan-be): VBOX (booked by me) t332v starts: host snapshot $SN, 1 test package (kernel 385cee55 + injected bfs + disk_systems/bfs ds.msg2), restore + delete after." >> $C
V 'shutdown' > /dev/null; waitoff || { H "$VBM controlvm $VMN poweroff" > /dev/null; waitoff; }
H "$VBM snapshot $VMN take $SN --description \"nvmm-audit (alan-be) t332v; delete after\"" | tail -1; H "$VBM snapshot $VMN list" | grep -q $SN || { echo "NO SNAPSHOT"; H "$VBM startvm $VMN --type headless"; rel "t332v stopped before any change."; exit 1; }
H "$VBM startvm $VMN --type headless" | tail -1; waitup || { undo "did not come up"; exit 1; }; sleep 20
T=900 V 'cd ~/b332; H=$(ls /boot/system/packages/haiku-r1*3596*x86_64.hpkg); rm -rf d; mkdir d; package extract -C d $H && ls d/add-ons/disk_systems/bfs > /dev/null && cp kernel_x86_64 d/kernel_x86_64 && cp bfs.fix4.inj4 d/add-ons/kernel/file_systems/bfs && cp out/ds.msg2 d/add-ons/disk_systems/bfs && sed -i "s/^\(version[[:space:]].*\)-[0-9]*$/\1-9832/" d/.PackageInfo && package create -C d haiku-t332.hpkg > /dev/null 2>&1; rm -rf d; ls haiku-t332.hpkg' | grep -q hpkg || { undo "package failed"; exit 1; }
T=300 V "pkgman install -y ~/b332/haiku-t332.hpkg 2>&1 | tail -1; sync"; V "shutdown -r" > /dev/null; sleep 20; waitup || { H "$VBM controlvm $VMN reset" > /dev/null; waitup || { undo "not up after install"; exit 1; }; }
v=$(V 'for f in kernel_x86_64:/boot/system/kernel_x86_64 bfs.fix4.inj4:/boot/system/add-ons/kernel/file_systems/bfs out/ds.msg2:/boot/system/add-ons/disk_systems/bfs; do b=${f%%:*}; l=${f#*:}; [ "$(md5sum < ~/b332/$b)" = "$(md5sum < $l)" ] && echo "LOADED $b $(md5sum < $l | cut -c1-8)" || echo "MISMATCH $b"; done'); echo "$v"
[ "$(echo "$v" | grep -c ^LOADED)" = 3 ] || { undo "not loaded"; exit 1; }
T=1500 V 'bash ~/b332/tt330.sh vbmsg2 kernel_x86_64; cat ~/b332/res330-vbmsg2/out.txt' > $W/res332v-vbmsg2.txt; tail -2 $W/res332v-vbmsg2.txt
grep -a "^== \|exit\|could not be completed\|not known\|not repaired\|could not be rebuilt\|lack some\|Repairing failed\|PANIC lines" $W/res332v-vbmsg2.txt
undo "t332v done"; echo T332VEND
