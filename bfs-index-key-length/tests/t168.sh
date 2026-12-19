# t168.sh (Windows side): VM 108 (x86_64, SSD, stock 2732): 1 h soak of bfs-index-key-length. b = kernel main 17bbcf27 + bfs.kl
# 932dad73 (a54bc2fd33): kl2.sh with a 3600 s soak on the scratch disk. Own snapshot, rollback after.
S=$SCRATCH; W=$S/lapn/b168; C=$SCRATCH0/t15585/COORDINATION.md; SN=nvmm168-claude
P() { timeout ${T:-120} ssh -i $HOME/.ssh/proxmox_root_ed25519 -o IdentitiesOnly=yes -o ConnectTimeout=10 root@HOST "$1" < /dev/null; }
V() { timeout ${T:-30} sh $S/vm8.sh "$1" < /dev/null 2>/dev/null; }
Vin() { timeout 180 sh $S/vm8.sh "$1" 2>/dev/null; }
up() { sleep 60; for i in $(seq 1 60); do m=$(V 'ps | grep -c "[b]in/sleep 999998"'); case "$m" in 0) return 0;; esac; sleep 10; done; return 1; }
mark() { V "(nohup sleep 999998 > /dev/null 2>&1 &)"; echo "marker $(V 'ps | grep -c "[b]in/sleep 999998"')"; }
rel() { echo "- 2026-12-19 $(date +%H:%M) nvmm-audit (alan-be): VM 108 RELEASED: $1" >> $C; }
k0=$(V 'md5sum /boot/system/kernel_x86_64 | cut -c1-8'); b0=$(V 'md5sum /boot/system/add-ons/kernel/file_systems/bfs | cut -c1-8'); echo "stock kernel $k0 bfs $b0"; [ "$k0" = d4292f36 ] || { echo "NOT THE EXPECTED STOCK ($k0), stop"; exit 1; }
P 'qm listsnapshot 108' | grep -v "pre-base-update-claude\|current" | grep -q '\->' && { P 'qm listsnapshot 108'; echo "OTHER SNAPSHOT PRESENT, stop"; exit 1; }
V sync; P "qm snapshot 108 $SN --description 'nvmm-audit (alan-be) t168 bfs index key-length soak; delete after'"; P 'qm listsnapshot 108' | grep -q $SN || { echo "NO SNAPSHOT, stop"; exit 1; }
V 'mkdir -p ~/b168/out'; for f in out/kernel.main out/bfs.kl kl2.sh symcheck.sh; do Vin "cat > ~/b168/$f" < $W/$f; l=$(md5sum < $W/$f | cut -c1-8); r=$(V "md5sum < ~/b168/$f | cut -c1-8"); echo "copy $f: $l $r"; [ "$l" = "$r" ] || { echo "COPY FAILED"; BAD=1; break; }; done
[ -z "$BAD" ] && for b in kl; do s=$(V "bash ~/b168/symcheck.sh ~/b168/out/bfs.$b ~/b168/out/kernel.main"); echo "sym bfs.$b: $s"; echo "$s" | grep -q SYMOK || { echo "SYMBOLS MISSING"; BAD=1; }; done
[ -z "$BAD" ] && T=600 V 'cd ~/b168; H=$(ls /boot/system/packages/haiku-r1*2732*x86_64.hpkg); for v in "b kl 9863 main"; do set -- $v; rm -rf d; mkdir d; package extract -C d $H && [ -f d/kernel_x86_64 ] && cp out/kernel.$4 d/kernel_x86_64 && cp out/bfs.$2 d/add-ons/kernel/file_systems/bfs && sed -i "s/^\(version[[:space:]].*\)-[0-9]*\$/\1-$3/" d/.PackageInfo && package create -C d haiku-$1.hpkg > /dev/null 2>&1; echo "pkg $1 rc $? $(grep ^version d/.PackageInfo)"; done; rm -rf d; pkgman uninstall -y haiku_devel > /dev/null 2>&1; echo "devel left $(ls /boot/system/packages | grep -c _devel-r1)"'
[ -z "$BAD" ] && for v in "b kl main"; do set -- $v; echo "== $(date +%T) install $1: kernel $3 + bfs $2"; mark; T=300 V "pkgman install -y ~/b168/haiku-$1.hpkg 2>&1 | tail -1; sync; (sleep 1; shutdown -r) > /dev/null 2>&1 &"
 up || { echo "NOT BACK after $1 install: rolling back"; break; }
 k=$(V "md5sum /boot/system/kernel_x86_64 | cut -c1-8"); b=$(V "md5sum /boot/system/add-ons/kernel/file_systems/bfs | cut -c1-8"); wk=$(md5sum < $W/out/kernel.$3 | cut -c1-8); wb=$(md5sum < $W/out/bfs.$2 | cut -c1-8)
 echo "$1 loaded: kernel $k (want $wk), bfs $b (want $wb)"; [ -n "$k" ] && [ "$k" = "$wk" ] && [ "$b" = "$wb" ] || { echo "$1: WRONG BUILD, skip"; continue; }
 { V "(nohup bash ~/b168/kl2.sh /dev/disk/scsi/0/0/0/raw 3600 > ~/b168/sd-$1.out 2>&1 &)"; for i in $(seq 1 220); do sleep 20; o=$(T=40 V "cat ~/b168/sd-$1.out"); [ -n "$o" ] && echo "$o" > $W/sd-$1.txt; grep -q "ALL-END\|NOMOUNT\|mkfs failed\|boot disk" $W/sd-$1.txt 2>/dev/null && break; done
 grep -q ALL-END $W/sd-$1.txt || echo "$1: NO END MARKER"; cat $W/sd-$1.txt | cut -c1-170; }
 V "grep -c 'PANIC\|vm_page_fault\|kernel_debugger' /var/log/syslog" | sed "s/^/$1 syslog panic lines: /" || echo "$1: VM NOT ANSWERING"; done
echo "== $(date +%T) rollback"; T=300 P "qm rollback 108 $SN 2>&1 | tail -1; qm status 108; qm start 108 2>&1 | tail -1; sleep 5; qm delsnapshot 108 $SN 2>&1 | tail -1; qm listsnapshot 108"
sleep 90; for i in $(seq 1 30); do k=$(V 'md5sum /boot/system/kernel_x86_64 | cut -c1-8'); [ -n "$k" ] && break; sleep 10; done
b=$(V 'md5sum /boot/system/add-ons/kernel/file_systems/bfs | cut -c1-8'); d=$(V 'ls /boot/system/packages | grep -c _devel-r1'); s=$(P 'qm listsnapshot 108' | grep -c $SN); a=$(P 'qm config 108 | grep -c ^args')
echo "after rollback: kernel $k (want d4292f36), bfs $b (want $b0), devel $d, my snapshot left $s, args lines $a (want 1, the permanent NVMe disk)"
[ "$k" = d4292f36 ] && [ "$b" = "$b0" ] && [ "$s" = 0 ] && rel "rolled back to stock 2732 (kernel d4292f36, bfs $b, devel packages $d), my snapshot $SN deleted, pre-base-update-claude kept; scratch disk holds a test BFS (label klt)." || echo "ROLLBACK CHECK FAILED, VM 108 still booked"
echo T168END
