# t169.sh (Windows side): VM 109 (x86_gcc2, spinning disk, stock 2732): bfs-index-key-length. Builds bfs.kl (b169.sh), then a = kernel main
# 3e87b746 + bfs main 03eb478a, b = kernel main + bfs.kl; kl2.sh on the scratch disk scsi/0/0/0 each (600 s soak). Own snapshot, rollback after.
S=$SCRATCH; W=$S/lapn/b169; C=$SCRATCH0/t15585/COORDINATION.md; SN=nvmm169-claude
P() { timeout ${T:-120} ssh -i $HOME/.ssh/proxmox_root_ed25519 -o IdentitiesOnly=yes -o ConnectTimeout=10 root@HOST "$1" < /dev/null; }
V() { timeout ${T:-30} sh $S/v109.sh "$1" < /dev/null 2>/dev/null; }
Vin() { timeout 180 sh $S/v109.sh "$1" 2>/dev/null; }
up() { sleep 60; for i in $(seq 1 60); do m=$(V 'ps | grep -c "[b]in/sleep 999998"'); case "$m" in 0) return 0;; esac; sleep 10; done; return 1; }
mark() { V "(nohup sleep 999998 > /dev/null 2>&1 &)"; echo "marker $(V 'ps | grep -c "[b]in/sleep 999998"')"; }
rel() { echo "- 2026-12-19 $(date +%H:%M) nvmm-audit (alan-be): VM 109 RELEASED: $1" >> $C; }
k0=$(V 'md5sum /boot/system/kernel_x86 | cut -c1-8'); echo "stock kernel_x86 $k0"; [ "$k0" = 5106ec28 ] || { echo "NOT THE EXPECTED STOCK ($k0), stop"; exit 1; }
P 'qm listsnapshot 109' | grep -v "pre-base-update-claude\|current" | grep -q '\->' && { P 'qm listsnapshot 109'; echo "OTHER SNAPSHOT PRESENT, stop"; exit 1; }
V 'mkdir -p ~/b169/out'; for f in out/kernel.main out/bfs.main b169.sh 0001-bfs-let-attributes-that-are-too-short-for-their-inde.patch symcheck.sh kl2.sh; do Vin "cat > ~/b169/$f" < $W/$f; l=$(md5sum < $W/$f | cut -c1-8); r=$(V "md5sum < ~/b169/$f | cut -c1-8"); echo "copy $f: $l $r"; [ -n "$l" ] && [ "$l" = "$r" ] || { echo "COPY FAILED, stop"; exit 1; }; done
echo "== $(date +%T) build bfs.kl"; V '(nohup bash ~/b169/b169.sh > ~/b169/b169.out 2>&1 &)'; for i in $(seq 1 300); do sleep 20; V 'cat ~/b169/b169.out' > $W/b169.out; grep -q "B169END\|APPLYFAILED\|BUILDFAILED\|COPYFAILED" $W/b169.out && break; done; cat $W/b169.out | cut -c1-200
grep -q B169END $W/b169.out && ! grep -q IDENTICAL $W/b169.out || { echo "BUILD NOT OK, nothing changed (no snapshot)"; exit 1; }
T=60 V 'cat ~/b169/out/bfs.kl' > $W/out/bfs.kl; echo "bfs.kl here $(md5sum < $W/out/bfs.kl | cut -c1-8)"
for b in main kl; do s=$(V "bash ~/b169/symcheck.sh ~/b169/out/bfs.$b ~/b169/out/kernel.main"); echo "sym bfs.$b: $s"; echo "$s" | grep -q SYMOK || { echo "SYMBOLS MISSING, stop before any change"; exit 1; }; done
V sync; P "qm snapshot 109 $SN --description 'nvmm-audit (alan-be) t169 bfs index key-length; delete after'"; P 'qm listsnapshot 109' | grep -q $SN || { echo "NO SNAPSHOT, stop"; exit 1; }
T=600 V 'cd ~/b169; H=$(ls /boot/system/packages/haiku-r1*2732*x86_gcc2.hpkg); for v in "a main 9870" "b kl 9871"; do set -- $v; rm -rf d; mkdir d; package extract -C d $H && [ -f d/kernel_x86 ] && cp out/kernel.main d/kernel_x86 && cp out/bfs.$2 d/add-ons/kernel/file_systems/bfs && sed -i "s/^\(version[[:space:]].*\)-[0-9]*\$/\1-$3/" d/.PackageInfo && package create -C d haiku-$1.hpkg > /dev/null 2>&1; echo "pkg $1 rc $? $(grep ^version d/.PackageInfo)"; done; rm -rf d; pkgman uninstall -y haiku_devel haiku_x86_devel > /dev/null 2>&1; echo "devel left $(ls /boot/system/packages | grep -c _devel-r1)"'
for v in "a main" "b kl"; do set -- $v; echo "== $(date +%T) install $1: kernel main + bfs $2"; mark; T=300 V "pkgman install -y ~/b169/haiku-$1.hpkg 2>&1 | tail -1; sync; (sleep 1; shutdown -r) > /dev/null 2>&1 &"
 up || { echo "NOT BACK after $1 install: rolling back"; break; }
 k=$(V "md5sum /boot/system/kernel_x86 | cut -c1-8"); b=$(V "md5sum /boot/system/add-ons/kernel/file_systems/bfs | cut -c1-8"); wb=$(md5sum < $W/out/bfs.$2 | cut -c1-8)
 echo "$1 loaded: kernel $k (want 3e87b746), bfs $b (want $wb)"; [ "$k" = 3e87b746 ] && [ -n "$b" ] && [ "$b" = "$wb" ] || { echo "$1: WRONG BUILD, skip"; continue; }
 V "(nohup bash ~/b169/kl2.sh /dev/disk/scsi/0/0/0/raw 600 > ~/b169/sd-$1.out 2>&1 &)"; for i in $(seq 1 75); do sleep 20; o=$(T=40 V "cat ~/b169/sd-$1.out"); [ -n "$o" ] && echo "$o" > $W/sd-$1.txt; grep -q "ALL-END\|NOMOUNT\|mkfs failed\|boot disk" $W/sd-$1.txt 2>/dev/null && break; done
 grep -q ALL-END $W/sd-$1.txt || echo "$1: NO END MARKER"; cat $W/sd-$1.txt | cut -c1-170
 V "grep -c 'PANIC\|vm_page_fault\|kernel_debugger' /var/log/syslog" | sed "s/^/$1 syslog panic lines: /" || echo "$1: VM NOT ANSWERING"; done
echo "== $(date +%T) rollback"; T=300 P "qm rollback 109 $SN 2>&1 | tail -1; qm status 109; qm start 109 2>&1 | tail -1; sleep 5; qm delsnapshot 109 $SN 2>&1 | tail -1; qm listsnapshot 109"
sleep 90; for i in $(seq 1 30); do k=$(V 'md5sum /boot/system/kernel_x86 | cut -c1-8'); [ -n "$k" ] && break; sleep 10; done
b=$(V 'md5sum /boot/system/add-ons/kernel/file_systems/bfs | cut -c1-8'); d=$(V 'ls /boot/system/packages | grep -c _devel-r1'); s=$(P 'qm listsnapshot 109' | grep -c $SN); a=$(P 'qm config 109 | grep -c ^args')
echo "after rollback: kernel $k (want 5106ec28), bfs $b (want aa58bc87), devel $d, my snapshot left $s, args lines $a"
[ "$k" = 5106ec28 ] && [ "$b" = aa58bc87 ] && [ "$s" = 0 ] && [ "$a" = 0 ] && rel "rolled back to stock 2732 (kernel_x86 5106ec28, bfs aa58bc87, devel packages $d), my snapshot $SN deleted, pre-base-update-claude kept." || echo "ROLLBACK CHECK FAILED, VM 109 NOT RELEASED"
echo T169END
