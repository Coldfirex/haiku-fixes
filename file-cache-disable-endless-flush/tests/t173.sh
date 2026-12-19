# t173.sh (Windows side): VM 109 (x86_gcc2, spinning disk, stock 2732): vm-write-error-alone A/B with the O_NOCACHE loop. Builds kernel.we
# (b173.sh), then we = kernel.we + bfs main 03eb478a, m = kernel main 3e87b746 + bfs main; we1.sh full (2048 extents) on the scratch disk
# scsi/0/0/0 each; m is expected to loop. Own snapshot, hard rollback after.
S=$SCRATCH; W=$S/lapn/b173; C=$SCRATCH0/t15585/COORDINATION.md; SN=nvmm173-claude; DEV=/dev/disk/scsi/0/0/0/raw
P() { timeout ${T:-120} ssh -i $HOME/.ssh/proxmox_root_ed25519 -o IdentitiesOnly=yes -o ConnectTimeout=10 root@HOST "$1" < /dev/null; }
V() { timeout ${T:-30} sh $S/v109.sh "$1" < /dev/null 2>/dev/null; }
Vin() { timeout 180 sh $S/v109.sh "$1" 2>/dev/null; }
up() { sleep 60; for i in $(seq 1 60); do m=$(V 'ps | grep -c "[b]in/sleep 999998"'); case "$m" in 0) return 0;; esac; sleep 10; done; return 1; }
mark() { V "(nohup sleep 999998 > /dev/null 2>&1 &)"; echo "marker $(V 'ps | grep -c "[b]in/sleep 999998"')"; }
rel() { echo "- 2026-12-19 $(date +%H:%M) nvmm-audit (alan-be): VM 109 RELEASED: $1" >> $C; }
k0=$(V 'md5sum /boot/system/kernel_x86 | cut -c1-8'); b0=$(V 'md5sum /boot/system/add-ons/kernel/file_systems/bfs | cut -c1-8'); echo "stock kernel_x86 $k0 bfs $b0"; [ "$k0" = 5106ec28 ] || { echo "NOT THE EXPECTED STOCK ($k0), stop"; exit 1; }
P 'qm listsnapshot 109' | grep -v "pre-base-update-claude\|current" | grep -q '\->' && { P 'qm listsnapshot 109'; echo "OTHER SNAPSHOT PRESENT, stop"; exit 1; }
V 'rm -rf ~/b173; mkdir -p ~/b173/out'; for f in out/kernel.main out/bfs.main b173.sh 0001-kernel-vm-report-that-modified-pages-could-not-be-wr.patch symcheck.sh we1.sh frag.c ncopen.c trfs.c so2.sh; do Vin "cat > ~/b173/$f" < $W/$f; l=$(md5sum < $W/$f | cut -c1-8); r=$(V "md5sum < ~/b173/$f | cut -c1-8"); echo "copy $f: $l $r"; [ -n "$l" ] && [ "$l" = "$r" ] || { echo "COPY FAILED, stop"; exit 1; }; done
V 'sed -i "s#~/b170/#~/b173/#g" ~/b173/we1.sh; cd ~/b173 && gcc -O1 -o frag frag.c && gcc -O1 -o ncopen ncopen.c && gcc -O1 -o trfs trfs.c && echo "tools built"'
echo "== $(date +%T) build kernel.we"; V '(nohup bash ~/b173/b173.sh > ~/b173/b173.out 2>&1 &)'; for i in $(seq 1 400); do sleep 20; V 'cat ~/b173/b173.out' > $W/b173.out; grep -q "B173END\|APPLYFAILED\|BUILDFAILED\|COPYFAILED" $W/b173.out && break; done; cat $W/b173.out | cut -c1-200
grep -q B173END $W/b173.out && ! grep -q IDENTICAL $W/b173.out || { echo "BUILD NOT OK, nothing changed (no snapshot)"; exit 1; }
T=60 V 'cat ~/b173/out/kernel.we' > $W/out/kernel.we; echo "kernel.we here $(md5sum < $W/out/kernel.we | cut -c1-8)"
for k in main we; do s=$(V "bash ~/b173/symcheck.sh ~/b173/out/bfs.main ~/b173/out/kernel.$k"); echo "sym bfs.main on kernel.$k: $s"; echo "$s" | grep -q SYMOK || { echo "SYMBOLS MISSING, stop before any change"; exit 1; }; done
V sync; P "qm snapshot 109 $SN --description 'nvmm-audit (alan-be) t173 vm write error report A/B; delete after'"; P 'qm listsnapshot 109' | grep -q $SN || { echo "NO SNAPSHOT, stop"; exit 1; }
T=600 V 'cd ~/b173; H=$(ls /boot/system/packages/haiku-r1*2732*x86_gcc2.hpkg); for v in "we we 9876" "m main 9877"; do set -- $v; rm -rf d; mkdir d; package extract -C d $H && [ -f d/kernel_x86 ] && cp out/kernel.$2 d/kernel_x86 && cp out/bfs.main d/add-ons/kernel/file_systems/bfs && sed -i "s/^\(version[[:space:]].*\)-[0-9]*\$/\1-$3/" d/.PackageInfo && package create -C d haiku-$1.hpkg > /dev/null 2>&1; echo "pkg $1 rc $? $(grep ^version d/.PackageInfo)"; done; rm -rf d; pkgman uninstall -y haiku_devel haiku_x86_devel > /dev/null 2>&1; echo "devel left $(ls /boot/system/packages | grep -c _devel-r1)"'
for v in "we we" "m main"; do set -- $v; echo "== $(date +%T) install $1: kernel.$2 + bfs main"; mark; T=300 V "pkgman install -y ~/b173/haiku-$1.hpkg 2>&1 | tail -1; sync; (sleep 1; shutdown -r) > /dev/null 2>&1 &"
 up || { echo "NOT BACK after $1 install: rolling back"; break; }
 k=$(V "md5sum /boot/system/kernel_x86 | cut -c1-8"); b=$(V "md5sum /boot/system/add-ons/kernel/file_systems/bfs | cut -c1-8"); wk=$(md5sum < $W/out/kernel.$2 | cut -c1-8); wb=$(md5sum < $W/out/bfs.main | cut -c1-8)
 echo "$1 loaded: kernel $k (want $wk), bfs $b (want $wb)"; [ -n "$k" ] && [ "$k" = "$wk" ] && [ "$b" = "$wb" ] || { echo "$1: WRONG BUILD, skip"; continue; }
 T=300 V "bash ~/b173/so2.sh $DEV 120 2>&1" | sed "s/^/$1 so2: /" | cut -c1-170
 V "(nohup bash ~/b173/we1.sh $DEV full 2048 > ~/b173/r-$1.out 2>&1 &)"; for i in $(seq 1 120); do sleep 20; o=$(T=40 V "cat ~/b173/r-$1.out"); [ -n "$o" ] && echo "$o" | grep -v "nodes processed" > $W/vm109-$1.txt; grep -q "WE1END\|NOMOUNT\|REFUSED" $W/vm109-$1.txt 2>/dev/null && break; done
 grep -q WE1END $W/vm109-$1.txt || echo "$1: NO END MARKER"; cut -c1-170 $W/vm109-$1.txt
 V "grep -c 'PANIC\|vm_page_fault\|kernel_debugger' /var/log/syslog" | sed "s/^/$1 syslog panic lines: /" || echo "$1: VM NOT ANSWERING"
 [ $1 = m ] && { sleep 180; echo "m after 3 more minutes: $(V 'echo answering; ps | grep -c "[n]copen" | sed "s/^/ncopen running: /"; uptime' | tr '\n' ' ')"; }
done
echo "== $(date +%T) rollback"; T=300 P "qm stop 109 2>&1 | tail -1; qm rollback 109 $SN 2>&1 | tail -1; qm status 109; qm start 109 2>&1 | tail -1; sleep 5; qm delsnapshot 109 $SN 2>&1 | tail -1; qm listsnapshot 109"
sleep 120; for i in $(seq 1 30); do k=$(V 'md5sum /boot/system/kernel_x86 | cut -c1-8'); [ -n "$k" ] && break; sleep 10; done
b=$(V 'md5sum /boot/system/add-ons/kernel/file_systems/bfs | cut -c1-8'); d=$(V 'ls /boot/system/packages | grep -c _devel-r1'); s=$(P 'qm listsnapshot 109' | grep -c $SN)
echo "after rollback: kernel $k (want 5106ec28), bfs $b (want $b0), devel $d (want 2), my snapshot left $s"
[ "$k" = 5106ec28 ] && [ "$b" = "$b0" ] && [ "$s" = 0 ] && rel "rolled back to stock 2732 (kernel_x86 5106ec28, bfs $b, devel packages $d), my snapshot $SN deleted, pre-base-update-claude kept; scratch disk holds a test BFS (label we)." || echo "ROLLBACK CHECK FAILED, VM 109 still booked"
echo T173END
