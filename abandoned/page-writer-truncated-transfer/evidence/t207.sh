# t207.sh: 32-bit (x86_gcc2h) on VM 109: does the dma_resources.cpp:656 ASSERT (t205 B) come with the page-writer fix or without it too? A, B, A2, B2: trfs 600 s each, no cap.
# Snapshot (VM stopped), boot ide1 with an own serial file, build kernel_x86 + bfs from main 76688df9fd and the kernel again
# with the fix on the VM (b207.sh), then A = main kernel, B = fixed kernel, both with that bfs: pt2.sh (ptrace, mmleak,
# iomix 600 s, stressor sweep, checkfs). Rollback to the snapshot (restores disks and config), delete it, leave VM 110 stopped.
S=$SCRATCH; W=$S/lapn/b207; C=$SCRATCH0/t15585/COORDINATION.md; VM=109; ACC=v109.sh; SN=nvmm207-claude; K0=5106ec28
P() { timeout ${T:-120} ssh -i $HOME/.ssh/proxmox_root_ed25519 -o IdentitiesOnly=yes -o ConnectTimeout=10 root@192.168.250.240 "$1" < /dev/null; }
V() { timeout ${T:-30} sh $S/$ACC "$1" < /dev/null 2>/dev/null; }
Vin() { timeout 180 sh $S/$ACC "$1" 2>/dev/null; }
rel() { echo "- $(date "+%F %H:%M") nvmm-audit (alan-be): VM $VM RELEASED: $1" >> $C; }
cfgmd5() { P "awk '/^\\[/{exit} {print}' /etc/pve/qemu-server/$VM.conf | grep -vE '^(meta|vmgenid|parent):' | md5sum | cut -c1-8"; }
IP=$(grep -o "192\.168\.[0-9.]*" $S/$ACC | head -1)
MAC=$(P "qm config $VM | sed -n 's/^net0: virtio=\([0-9A-Fa-f:]*\),.*/\1/p'" | tr A-F a-f)
isvm() { m=$(V "ifconfig 2>/dev/null | grep -io 'address: [0-9a-f:]\{17\}' | head -1" | grep -io "[0-9a-f:]\{17\}" | tr A-F a-f); [ -n "$MAC" ] && [ "$m" = "$MAC" ]; }
waitup() { sleep 45; for i in $(seq 1 60); do u=$(V 'uptime'); [ -n "$u" ] && return 0; sleep 10; done; return 1; }
dead() { echo "$1: VM NOT ANSWERING $(date +%T), ping $(ping -n 1 -w 2000 $IP | grep -q TTL= && echo ok || echo no)"
 P "echo 'info registers -a' | qm monitor $VM" | grep -E "EIP=|CPL=|EFL=|HLT" | tr -s " " > $W/regs-$1.txt; head -6 $W/regs-$1.txt | cut -c1-120
 P "tail -c 30000 $SER" | tr -d '\r' > $W/ser-$1.txt; echo "$1 serial panic lines: $(grep -a -c 'PANIC\|kdebug' $W/ser-$1.txt)"; grep -a -A25 -m1 "PANIC" $W/ser-$1.txt | cut -c1-150; }
undo() { echo "== $(date +%T) rollback ($1)"; T=300 P "qm stop $VM 2>&1 | tail -1; qm rollback $VM $SN 2>&1 | tail -1; qm delsnapshot $VM $SN 2>&1 | tail -1; rm -f $SER; qm start $VM 2>&1 | tail -1"
 waitup; k2=$(V "md5sum /boot/system/kernel_x86 | cut -c1-8"); d2=$(V "ls /boot/system/packages | grep -c haiku.*devel"); isvm && echo "after rollback: VM $VM up, kernel $k2 (want $K0), devel $d2 (want 2)"
 n=$(P "qm listsnapshot $VM" | grep -c $SN); st=$(P "qm status $VM"); [ "$k2" = $K0 ] && [ "$d2" = 2 ] || st="not-stock"; cfg2=$(cfgmd5); sf=$(P "ls $SER 2>/dev/null | wc -l")
 echo "after rollback: snapshot left $n, $st, config $cfg2 (want $cfg0), serial file left $sf"
 [ "$n" = 0 ] && [ "$cfg2" = "$cfg0" ] && [ "$sf" = 0 ] && case "$st" in *running*) true;; *) false;; esac && rel "rolled back to the base (disks and config as before, snapshot $SN deleted), running. $1" || echo "ROLLBACK CHECK FAILED, VM $VM still booked"; }
st=$(P "qm status $VM"); case "$st" in *running*) ;; *) echo "VM $VM NOT RUNNING ($st), stop"; exit 1;; esac
P "qm listsnapshot $VM" | grep -v "current\|pre-base-update-claude" | grep -q '\->' && { P "qm listsnapshot $VM"; echo "OTHER SNAPSHOT PRESENT, stop"; exit 1; }
[ -n "$(P "qm config $VM | sed -n 's/^args: //p'")" ] && { echo "VM $VM HAS ARGS, stop"; exit 1; }
cfg0=$(cfgmd5); SER=/tmp/nvmm207-ser$VM.log; echo "config md5 before: $cfg0, MAC $MAC"
T=200 P "qm shutdown $VM --timeout 120 2>&1 | tail -1; qm stop $VM 2>/dev/null"; P "qm snapshot $VM $SN --description 'nvmm-audit (alan-be) t207 32-bit page-writer-truncated-transfer A/B; delete after'"; P "qm listsnapshot $VM" | grep -q $SN || { echo "NO SNAPSHOT, stop"; exit 1; }
T=200 P "qm shutdown $VM --timeout 120 2>&1 | tail -1; qm stop $VM 2>/dev/null; rm -f $SER; qm set $VM --args '-serial file:$SER' 2>&1 | tail -1; qm start $VM 2>&1 | tail -1"
waitup || { dead start; undo "did not come up"; exit 1; }
isvm || { echo "THE VM AT $IP IS NOT VM $VM (MAC mismatch), stop"; undo "MAC mismatch at start"; exit 1; }
k0=$(V 'md5sum /boot/system/kernel_x86 | cut -c1-8'); echo "identity: VM $VM MAC matches; kernel $k0 (want $K0), arch $(V 'uname -m')"
[ "$k0" = $K0 ] || { echo "NOT THE EXPECTED 32-BIT STOCK, stop"; undo "wrong disk"; exit 1; }
V 'ls -d ~/perf32/tree/generated/download > /dev/null 2>&1 && echo tree' | grep -q tree || { echo "NO ~/perf32 BUILD TREE, stop"; undo "no build tree"; exit 1; }
V 'rm -rf ~/b207; mkdir -p ~/b207/out'; for f in b207.sh 0004-pw.patch symcheck.sh pf2.sh trfs.c; do tr -d '\r' < $W/$f > $W/.cp; Vin "cat > ~/b207/$f" < $W/.cp; l=$(md5sum < $W/.cp | cut -c1-8); r=$(V "md5sum < ~/b207/$f | cut -c1-8"); echo "copy $f: $l $r"; [ -n "$r" ] && [ "$l" = "$r" ] || { echo "COPY FAILED, stop"; undo "copy failed"; exit 1; }; done; rm -f $W/.cp
V 'cd ~/b207 && setarch x86 gcc -O1 -o trfs trfs.c -lpthread 2>&1 | head -3; ls trfs 2>/dev/null | wc -l' | tail -1 | grep -q 1 || { echo "TEST BUILD FAILED, stop"; undo "test build failed"; exit 1; }
echo "stress-ng: $(V 'which stress-ng || setarch x86 which stress-ng' | head -1)"
echo "== $(date +%T) build on the VM"; V "(nohup bash ~/b207/b207.sh > ~/b207/b207.out 2>&1 &)"
for i in $(seq 1 240); do sleep 30; o=$(T=40 V "cat ~/b207/b207.out; echo __ALIVE__"); case "$o" in *__ALIVE__*) echo "$o" | grep -v __ALIVE__ > $W/b207.out;; esac; grep -q "B207END\|FAILED" $W/b207.out && break; done
cat $W/b207.out | cut -c1-160; grep -q B207END $W/b207.out || { echo "BUILD DID NOT FINISH, stop"; undo "build failed"; exit 1; }
KA=$(V 'md5sum ~/b207/out/kernel.main | cut -c1-8'); KB=$(V 'md5sum ~/b207/out/kernel.pw | cut -c1-8'); BB=$(V 'md5sum ~/b207/out/bfs.base | cut -c1-8')
for k in kernel.main kernel.pw; do s=$(V "bash ~/b207/symcheck.sh ~/b207/out/bfs.base ~/b207/out/$k"); echo "sym bfs on $k: $s"; echo "$s" | grep -q SYMOK || { echo "SYMBOLS MISSING, stop"; undo "symbols missing"; exit 1; }; done
mk() { T=900 V "cd ~/b207; H=\$(ls /boot/system/packages/haiku-r1*2732*x86_gcc2.hpkg); rm -rf d; mkdir d; package extract -C d \$H && cp out/$2 d/kernel_x86 && cp out/bfs.base d/add-ons/kernel/file_systems/bfs && sed -i \"s/^\\(version[[:space:]].*\\)-[0-9]*\\\$/\\1-$3/\" d/.PackageInfo && package create -C d $1 > /dev/null 2>&1; rm -rf d; ls -l $1 | wc -l"; }
[ "$(mk pa.hpkg kernel.main 9891)" = 1 ] && [ "$(mk pb.hpkg kernel.pw 9892)" = 1 ] || { echo "PACKAGE FAILED, stop"; undo "package failed"; exit 1; }
run() { # run <label> <pkg> <want-kernel> <seconds> <phases> <polls>
 [ -n "$(V uptime)" ] || { echo "$1: VM not answering before the run (KDL?), reset"; T=200 P "qm stop $VM 2>&1 | tail -1; sleep 3; qm start $VM 2>&1 | tail -1"; waitup || { dead $1; return 1; }; }
 T=300 V "pkgman install -y ~/b207/$2 2>&1 | tail -1; sync"; V "(nohup sleep 999998 > /dev/null 2>&1 &)" > /dev/null
 T=200 P "qm shutdown $VM --timeout 120 2>&1 | tail -1; qm stop $VM 2>/dev/null; sleep 3; qm start $VM 2>&1 | tail -1"
 waitup || { dead $1; return 1; }; isvm || { echo "$1: THE VM AT $IP IS NOT VM $VM after restart, stop"; return 1; }
 [ "$(V 'ps | grep -c "[b]in/sleep 999998"')" = 0 ] || { echo "$1: DID NOT REBOOT"; return 1; }
 k=$(V 'md5sum /boot/system/kernel_x86 | cut -c1-8'); b=$(V 'md5sum /boot/system/add-ons/kernel/file_systems/bfs | cut -c1-8'); echo "$1 loaded: kernel $k (want $3), bfs $b (want $BB)"
 [ "$k" = "$3" ] && [ "$b" = "$BB" ] || { echo "$1: WRONG BUILD, skipping"; return 1; }
 pn0=$(P "grep -a -c PANIC $SER 2>/dev/null"); pn0=${pn0:-0}
 V "(CAP=10000000 nohup bash ~/b207/pf2.sh $DEV $4 '$5' $1 > ~/b207/$1.out 2>&1 &)"; echo "$1 started $(date +%T)"
 local miss=0 i o; for i in $(seq 1 $6); do sleep 30; o=$(T=40 V "cat ~/b207/$1.out; echo __ALIVE__")
  case "$o" in *__ALIVE__*) miss=0; echo "$o" | grep -v '^__ALIVE__$' > $W/$1.out;; *) miss=$((miss+1)); echo "$(date +%T) $1: login miss $miss";; esac
  pn=$(P "grep -a -c PANIC $SER 2>/dev/null"); [ "${pn:-0}" -gt "$pn0" ] && { echo "$1: PANIC in the serial log"; dead $1; return 1; }
  [ $miss -ge 10 ] && { dead $1; return 1; }; grep -q "PF2END\|NOMOUNT\|REFUSED" $W/$1.out && break; done
 grep -q PF2END $W/$1.out || echo "$1: NO END MARKER"; grep -v "nodes processed" $W/$1.out | cut -c1-160; }
DEV=$(V "bd=\$(df /boot | sed -n \"s/.*Device: *\\(\\/dev\\/disk\\/.*\\)\\/[0-9]*\$/\\1/p\"); for d in \$(find /dev/disk -name raw); do [ \$(dirname \$d) = \"\$bd\" ] && continue; s=\$(dd if=\$d of=/dev/null bs=1M skip=4095 count=1 2>&1 | grep -c '^1+0 records in'); t=\$(dd if=\$d of=/dev/null bs=1M skip=4096 count=1 2>&1 | grep -c '^0+0 records in'); [ \"\$s\$t\" = 11 ] && echo \$d; done | head -1")
echo "4 GiB scratch disk: ${DEV:-none}"; [ -n "$DEV" ] || { echo "NO SCRATCH DISK, stop"; undo "no scratch disk"; exit 1; }
for r in A B A2 B2; do case $r in A*) p=pa.hpkg; k=$KA;; *) p=pb.hpkg; k=$KB;; esac; echo "== $(date +%T) $r (kernel $k)"; run $r $p $k 600 trfs 40; done
P "cat $SER 2>/dev/null" | tr -d "\r" | sed "s/\x1b\[[0-9;]*m//g" > $W/ser-all.txt; echo "serial log: $(wc -l < $W/ser-all.txt) lines, PANIC lines $(grep -a -c PANIC $W/ser-all.txt)"
undo "t207 done"
echo T207END
