# t144.sh (Windows side): VM 109 (x86_gcc2 + x86) soak of the BFS attribute fix: stock 2732 package with kernel_x86 = main 3e87b746 and
# bfs = main+#1658+attr 807ba706 (both built on VM 109 in t140); stress-ng filesystem class on the scratch disk; own snapshot
# nvmm144-claude first, rollback + delete after. No NVMe disk this time.
S=$SCRATCH; W=$S/lapn/b144; C=$SCRATCH0/t15585/COORDINATION.md; SN=nvmm144-claude
P() { timeout ${T:-120} ssh -i $HOME/.ssh/proxmox_root_ed25519 -o IdentitiesOnly=yes -o ConnectTimeout=10 root@HOST "$1" < /dev/null; }
V() { timeout ${T:-30} sh $S/v109.sh "$1" < /dev/null 2>/dev/null; }
Vin() { timeout 180 sh $S/v109.sh "$1" 2>/dev/null; }
up() { sleep 60; for i in $(seq 1 60); do m=$(V 'ps | grep -c "[b]in/sleep 999998"'); case "$m" in 0) return 0;; esac; sleep 10; done; return 1; }
mark() { V "(nohup sleep 999998 > /dev/null 2>&1 &)"; echo "marker $(V 'ps | grep -c "[b]in/sleep 999998"')"; }
rel() { echo "- 2026-12-19 $(date +%H:%M) nvmm-audit (alan-be): VM 109 RELEASED: $1" >> $C; }
k0=$(V 'md5sum /boot/system/kernel_x86 | cut -c1-8'); echo "stock kernel_x86 $k0"; [ "$k0" = 5106ec28 ] || { echo "NOT THE EXPECTED STOCK ($k0), stop"; exit 1; }
[ "$(P 'qm config 109 | grep -c ^args')" = 0 ] || { echo "VM 109 HAS AN ARGS LINE, stop"; exit 1; }
P 'qm listsnapshot 109' | grep -v "pre-base-update-claude\|current" | grep -q '\->' && { P 'qm listsnapshot 109'; echo "OTHER SNAPSHOT PRESENT, stop"; exit 1; }
V sync; P "qm snapshot 109 $SN --description 'nvmm-audit (alan-be) t144 32-bit soak of the BFS attribute fix; delete after'"; P 'qm listsnapshot 109' | grep -q $SN || { echo "NO SNAPSHOT, stop"; exit 1; }
V 'mkdir -p ~/b144/out'; for f in out/kernel.main out/bfs.attr sn144.sh symcheck.sh; do Vin "cat > ~/b144/$f" < $W/$f; l=$(md5sum < $W/$f | cut -c1-8); r=$(V "md5sum < ~/b144/$f | cut -c1-8"); echo "copy $f: $l $r"; [ "$l" = "$r" ] || { echo "COPY FAILED"; BAD=1; break; }; done
[ -z "$BAD" ] && { s=$(V 'bash ~/b144/symcheck.sh ~/b144/out/bfs.attr ~/b144/out/kernel.main'); echo "sym: $s"; echo "$s" | grep -q SYMOK || { echo "SYMBOLS MISSING"; BAD=1; }; }
[ -z "$BAD" ] && T=600 V 'cd ~/b144; H=$(ls /boot/system/packages/haiku-r1*2732*x86_gcc2.hpkg); rm -rf d; mkdir d; package extract -C d $H && [ -f d/kernel_x86 ] && cp out/kernel.main d/kernel_x86 && cp out/bfs.attr d/add-ons/kernel/file_systems/bfs && sed -i "s/^\(version[[:space:]].*\)-[0-9]*\$/\1-9845/" d/.PackageInfo && package create -C d haiku-s1.hpkg > /dev/null 2>&1; echo "pkg rc $? $(grep ^version d/.PackageInfo)"; rm -rf d; pkgman uninstall -y haiku_devel haiku_x86_devel > /dev/null 2>&1; echo "devel left $(ls /boot/system/packages | grep -c _devel-r1)"'
[ -z "$BAD" ] && { echo "== $(date +%T) install"; mark; T=300 V "pkgman install -y ~/b144/haiku-s1.hpkg 2>&1 | tail -1; sync; (sleep 1; shutdown -r) > /dev/null 2>&1 &"
 if up; then k=$(V "md5sum /boot/system/kernel_x86 | cut -c1-8"); b=$(V "md5sum /boot/system/add-ons/kernel/file_systems/bfs | cut -c1-8"); wk=$(md5sum < $W/out/kernel.main | cut -c1-8); wb=$(md5sum < $W/out/bfs.attr | cut -c1-8)
  echo "loaded: kernel $k (want $wk), bfs $b (want $wb)"
  if [ -n "$k" ] && [ "$k" = "$wk" ] && [ "$b" = "$wb" ]; then V "(nohup bash ~/b144/sn144.sh > ~/b144/sn.out 2>&1 &)"; for i in $(seq 1 150); do sleep 20; o=$(T=40 V "cat ~/b144/sn.out"); [ -n "$o" ] && echo "$o" > $W/sn-s1.txt; grep -q "SNEND\|REFUSED\|NOMOUNT" $W/sn-s1.txt 2>/dev/null && break; done
   grep -q SNEND $W/sn-s1.txt || echo "NO END MARKER"; cat $W/sn-s1.txt | cut -c1-170; V "grep -c 'PANIC\|vm_page_fault\|kernel_debugger' /var/log/syslog" | sed "s/^/syslog panic lines: /" || echo "VM NOT ANSWERING"
  else echo "WRONG BUILD, no soak"; fi
 else echo "NOT BACK after install: rolling back"; fi; }
echo "== $(date +%T) rollback"; T=300 P "qm rollback 109 $SN 2>&1 | tail -1; qm status 109; qm start 109 2>&1 | tail -1; sleep 5; qm delsnapshot 109 $SN 2>&1 | tail -1; qm listsnapshot 109"
sleep 90; for i in $(seq 1 30); do k=$(V 'md5sum /boot/system/kernel_x86 | cut -c1-8'); [ -n "$k" ] && break; sleep 10; done
b=$(V 'md5sum /boot/system/add-ons/kernel/file_systems/bfs | cut -c1-8'); d=$(V 'ls /boot/system/packages | grep -c _devel-r1'); s=$(P 'qm listsnapshot 109' | grep -c $SN); a=$(P 'qm config 109 | grep -c ^args')
echo "after rollback: kernel $k (want 5106ec28), bfs $b (want aa58bc87), devel $d, my snapshot left $s, args lines $a"
[ "$k" = 5106ec28 ] && [ "$b" = aa58bc87 ] && [ "$s" = 0 ] && [ "$a" = 0 ] && rel "rolled back to stock 2732 (kernel_x86 5106ec28, bfs aa58bc87, devel packages $d), my snapshot $SN deleted, pre-base-update-claude kept." || echo "ROLLBACK CHECK FAILED, VM 109 still booked"
echo T144END
