# t171.sh (Windows side): VM 108 (x86_64, SSD, stock 2732): vm-write-error-alone A/B with the O_NOCACHE loop. we = kernel main + fix
# eb134d35 + bfs main 83642875, m = kernel main 0c089b9d + bfs main; we1.sh full on the scratch disk (scsi/0/0/0) each; the m run is
# expected to loop (needs the hard stop of the rollback). Own snapshot, rollback after.
S=$SCRATCH; W=$S/lapn/b170; C=$SCRATCH0/t15585/COORDINATION.md; SN=nvmm171-claude; DEV=/dev/disk/scsi/0/0/0/raw
P() { timeout ${T:-120} ssh -i $HOME/.ssh/proxmox_root_ed25519 -o IdentitiesOnly=yes -o ConnectTimeout=10 root@192.168.250.240 "$1" < /dev/null; }
V() { timeout ${T:-30} sh $S/vm8.sh "$1" < /dev/null 2>/dev/null; }
Vin() { timeout 180 sh $S/vm8.sh "$1" 2>/dev/null; }
up() { sleep 60; for i in $(seq 1 60); do m=$(V 'ps | grep -c "[b]in/sleep 999998"'); case "$m" in 0) return 0;; esac; sleep 10; done; return 1; }
mark() { V "(nohup sleep 999998 > /dev/null 2>&1 &)"; echo "marker $(V 'ps | grep -c "[b]in/sleep 999998"')"; }
rel() { echo "- 2026-12-19 $(date +%H:%M) nvmm-audit (alan-be): VM 108 RELEASED: $1" >> $C; }
k0=$(V 'md5sum /boot/system/kernel_x86_64 | cut -c1-8'); b0=$(V 'md5sum /boot/system/add-ons/kernel/file_systems/bfs | cut -c1-8'); echo "stock kernel $k0 bfs $b0"; [ "$k0" = d4292f36 ] || { echo "NOT THE EXPECTED STOCK ($k0), stop"; exit 1; }
P 'qm listsnapshot 108' | grep -v "pre-base-update-claude\|current" | grep -q '\->' && { P 'qm listsnapshot 108'; echo "OTHER SNAPSHOT PRESENT, stop"; exit 1; }
V sync; P "qm snapshot 108 $SN --description 'nvmm-audit (alan-be) t171 vm write error report A/B; delete after'"; P 'qm listsnapshot 108' | grep -q $SN || { echo "NO SNAPSHOT, stop"; exit 1; }
V 'rm -rf ~/b170; mkdir -p ~/b170/out'; for f in out/kernel.m out/kernel.we out/bfs.main symcheck.sh we1.sh frag.c ncopen.c; do Vin "cat > ~/b170/$f" < $W/$f; l=$(md5sum < $W/$f | cut -c1-8); r=$(V "md5sum < ~/b170/$f | cut -c1-8"); echo "copy $f: $l $r"; [ "$l" = "$r" ] || { echo "COPY FAILED"; BAD=1; break; }; done
[ -z "$BAD" ] && { V 'cd ~/b170 && gcc -O1 -o frag frag.c && gcc -O1 -o ncopen ncopen.c && echo "tools built"'; for k in m we; do s=$(V "bash ~/b170/symcheck.sh ~/b170/out/bfs.main ~/b170/out/kernel.$k"); echo "sym bfs.main on kernel.$k: $s"; echo "$s" | grep -q SYMOK || { echo "SYMBOLS MISSING"; BAD=1; }; done; }
[ -z "$BAD" ] && T=600 V 'cd ~/b170; H=$(ls /boot/system/packages/haiku-r1*2732*x86_64.hpkg); for v in "we 9874" "m 9875"; do set -- $v; rm -rf d; mkdir d; package extract -C d $H && [ -f d/kernel_x86_64 ] && cp out/kernel.$1 d/kernel_x86_64 && cp out/bfs.main d/add-ons/kernel/file_systems/bfs && sed -i "s/^\(version[[:space:]].*\)-[0-9]*\$/\1-$2/" d/.PackageInfo && package create -C d haiku-$1.hpkg > /dev/null 2>&1; echo "pkg $1 rc $? $(grep ^version d/.PackageInfo)"; done; rm -rf d; pkgman uninstall -y haiku_devel > /dev/null 2>&1; echo "devel left $(ls /boot/system/packages | grep -c _devel-r1)"'
[ -z "$BAD" ] && for b in we m; do echo "== $(date +%T) install $b: kernel.$b + bfs main"; mark; T=300 V "pkgman install -y ~/b170/haiku-$b.hpkg 2>&1 | tail -1; sync; (sleep 1; shutdown -r) > /dev/null 2>&1 &"
 up || { echo "NOT BACK after $b install: rolling back"; break; }
 k=$(V "md5sum /boot/system/kernel_x86_64 | cut -c1-8"); bb=$(V "md5sum /boot/system/add-ons/kernel/file_systems/bfs | cut -c1-8"); wk=$(md5sum < $W/out/kernel.$b | cut -c1-8); wb=$(md5sum < $W/out/bfs.main | cut -c1-8)
 echo "$b loaded: kernel $k (want $wk), bfs $bb (want $wb)"; [ -n "$k" ] && [ "$k" = "$wk" ] && [ "$bb" = "$wb" ] || { echo "$b: WRONG BUILD, skip"; continue; }
 T=900 V "bash ~/b170/we1.sh $DEV full 2>&1" > $W/vm108-$b.txt; grep -q WE1END $W/vm108-$b.txt || echo "$b: NO END MARKER"; cut -c1-170 $W/vm108-$b.txt
 V "grep -c 'PANIC\|vm_page_fault\|kernel_debugger' /var/log/syslog" | sed "s/^/$b syslog panic lines: /" || echo "$b: VM NOT ANSWERING"
 [ $b = m ] && { sleep 180; echo "m after 3 more minutes: $(V 'echo answering; ps | grep -c "[n]copen" | sed "s/^/ncopen running: /"; uptime' | tr '\n' ' ')"; }
done
echo "== $(date +%T) rollback"; T=300 P "qm stop 108 2>&1 | tail -1; qm rollback 108 $SN 2>&1 | tail -1; qm status 108; qm start 108 2>&1 | tail -1; sleep 5; qm delsnapshot 108 $SN 2>&1 | tail -1; qm listsnapshot 108"
sleep 90; for i in $(seq 1 30); do k=$(V 'md5sum /boot/system/kernel_x86_64 | cut -c1-8'); [ -n "$k" ] && break; sleep 10; done
b=$(V 'md5sum /boot/system/add-ons/kernel/file_systems/bfs | cut -c1-8'); d=$(V 'ls /boot/system/packages | grep -c _devel-r1'); s=$(P 'qm listsnapshot 108' | grep -c $SN); a=$(P 'qm config 108 | grep -c ^args')
echo "after rollback: kernel $k (want d4292f36), bfs $b (want $b0), devel $d, my snapshot left $s, args lines $a (want 1, the permanent NVMe disk)"
[ "$k" = d4292f36 ] && [ "$b" = "$b0" ] && [ "$s" = 0 ] && rel "rolled back to stock 2732 (kernel d4292f36, bfs $b, devel packages $d), my snapshot $SN deleted, pre-base-update-claude kept; scratch disk holds a test BFS (label we)." || echo "ROLLBACK CHECK FAILED, VM 108 still booked"
echo T171END
