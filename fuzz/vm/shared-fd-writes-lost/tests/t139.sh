# t139.sh (Windows side): VM 108 (x86_64, stock 2732): fd position lock, BFS O_APPEND fix, attribute fix, nvme_disk fix.
# Own snapshot t139-claude first; 4 test packages = installed 2732 haiku package with kernel/bfs/nvme_disk replaced; rollback + delete after.
S=$SCRATCH; W=$S/lapn/b138; C=$SCRATCH0/t15585/COORDINATION.md
P() { timeout ${T:-120} ssh -i $HOME/.ssh/proxmox_root_ed25519 -o IdentitiesOnly=yes -o ConnectTimeout=10 root@PVE_HOST "$1" < /dev/null; }
V() { timeout ${T:-30} sh $S/vm8.sh "$1" < /dev/null 2>/dev/null; }
Vin() { timeout 180 sh $S/vm8.sh "$1" 2>/dev/null; }
up() { sleep 60; for i in $(seq 1 60); do m=$(V 'ps | grep -c "[b]in/sleep 999998"'); case "$m" in 0) return 0;; esac; sleep 10; done; return 1; }
mark() { V "(nohup sleep 999998 > /dev/null 2>&1 &)"; echo "marker $(V 'ps | grep -c "[b]in/sleep 999998"')"; }
rel() { echo "- 2026-12-18 $(date +%H:%M) nvmm-audit (alan-be): VM 108 RELEASED: $1" >> $C; }
run() { # run <script> <tag> <end marker> <max minutes>
 V "(nohup bash ~/b139/$1 > ~/b139/$2.out 2>&1 &)"; n=$(( $4 * 3 )); for i in $(seq 1 $n); do sleep 20; o=$(T=40 V "cat ~/b139/$2.out"); [ -n "$o" ] && echo "$o" > $W/$2.txt; grep -q "$3\|REFUSED\|NOMOUNT" $W/$2.txt 2>/dev/null && break; done
 grep -q "$3" $W/$2.txt 2>/dev/null || echo "$2: NO END MARKER after $4 min"; cat $W/$2.txt | cut -c1-170; }
k0=$(V 'md5sum /boot/system/kernel_x86_64 | cut -c1-8'); [ "$k0" = d4292f36 ] || { echo "NOT STOCK ($k0), stop"; exit 1; }
P 'qm listsnapshot 108' | grep -q t139-claude || { V sync; P 'qm snapshot 108 t139-claude --description "nvmm-audit (alan-be) t139 tests; delete after"'; }; P 'qm listsnapshot 108'
P 'qm listsnapshot 108' | grep -q t139-claude || { echo "NO SNAPSHOT, stop"; exit 1; }
V 'mkdir -p ~/b139/in'
for f in in/kernel.main in/kernel.fdpos in/bfs.1658 in/bfs.attr in/bfs.append in/nvme_disk.base in/nvme_disk.fix pw139.sh atg139.sh nv139.sh sn139.sh symcheck.sh atg.cpp pwr.c; do Vin "cat > ~/b139/$f" < $W/$f; l=$(md5sum < $W/$f | cut -c1-8); r=$(V "md5sum < ~/b139/$f | cut -c1-8"); echo "copy $f: $l $r"; [ "$l" = "$r" ] || { echo "COPY FAILED, stop"; exit 1; }; done
for k in main fdpos; do for a in bfs.1658 bfs.attr bfs.append nvme_disk.base nvme_disk.fix; do s=$(V "bash ~/b139/symcheck.sh ~/b139/in/$a ~/b139/in/kernel.$k"); echo "sym $a on $k: $s"; echo "$s" | grep -q SYMOK || { echo "SYMBOLS MISSING, stop before any install"; exit 1; }; done; done
T=900 V 'cd ~/b139 && g++ -O2 -Wall -o atg atg.cpp -lpthread && gcc -O2 -Wall -Wno-format-truncation -o pwr pwr.c -lpthread && echo "tools built"; H=$(ls /boot/system/packages/haiku-r1*2732*.hpkg); md5sum $H | cut -c1-8
 mk() { rm -rf d; mkdir d; package extract -C d $H && [ -f d/add-ons/kernel/drivers/disk/nvme_disk ] || { echo "NO nvme_disk IN PACKAGE"; return 1; }; cp in/kernel.$2 d/kernel_x86_64 && cp in/bfs.$3 d/add-ons/kernel/file_systems/bfs && cp in/nvme_disk.$4 d/add-ons/kernel/drivers/disk/nvme_disk && sed -i "s/^\(version[[:space:]].*\)-[0-9]*\$/\1-$5/" d/.PackageInfo && package create -C d haiku-$1.hpkg > /dev/null 2>&1; echo "pkg $1 rc $? $(grep ^version d/.PackageInfo)"; }
 mk c1 main 1658 base 9821; mk c2 fdpos attr fix 9822; mk c3 main append base 9823; mk c4 fdpos append fix 9824; rm -rf d; pkgman uninstall -y haiku_devel > /dev/null 2>&1; echo "devel left $(ls /boot/system/packages | grep -c ^haiku_devel)"'
cfg() { case $1 in c1) echo "main 1658 base";; c2) echo "fdpos attr fix";; c3) echo "main append base";; c4) echo "fdpos append fix";; esac; }
for c in c1 c2 c3 c4; do set -- $(cfg $c); echo "== $(date +%T) install $c: kernel $1, bfs $2, nvme_disk $3"; mark; T=300 V "pkgman install -y ~/b139/haiku-$c.hpkg 2>&1 | tail -1; sync; (sleep 1; shutdown -r) > /dev/null 2>&1 &"
 up || { echo "NOT BACK after $c install: rolling back"; break; }
 k=$(V "md5sum /boot/system/kernel_x86_64 | cut -c1-8"); b=$(V "md5sum /boot/system/add-ons/kernel/file_systems/bfs | cut -c1-8"); n=$(V "md5sum /boot/system/add-ons/kernel/drivers/disk/nvme_disk | cut -c1-8")
 wk=$(md5sum < $W/in/kernel.$1 | cut -c1-8); wb=$(md5sum < $W/in/bfs.$2 | cut -c1-8); wn=$(md5sum < $W/in/nvme_disk.$3 | cut -c1-8)
 echo "$c loaded: kernel $k (want $wk), bfs $b (want $wb), nvme_disk $n (want $wn)"; [ "$k" = "$wk" ] && [ "$b" = "$wb" ] && [ "$n" = "$wn" ] || { echo "$c: WRONG BUILD, skip"; continue; }
 run pw139.sh pw-$c PWEND 20
 case $c in c1|c2) run atg139.sh atg-$c ATGEND 15; run nv139.sh nv-$c NVEND 25;; esac
 case $c in c1|c4) run sn139.sh sn-$c SNEND 40;; esac
 V "grep -c 'PANIC\|KERN: vm_page_fault\|kernel_debugger' /var/log/syslog" | sed "s/^/$c syslog panic lines: /"; done
echo "== $(date +%T) rollback"; T=300 P 'qm rollback 108 t139-claude 2>&1 | tail -2; qm status 108; qm start 108 2>&1 | tail -1; sleep 5; qm delsnapshot 108 t139-claude 2>&1 | tail -1; qm listsnapshot 108'
sleep 90; for i in $(seq 1 30); do k=$(V 'md5sum /boot/system/kernel_x86_64 | cut -c1-8'); [ -n "$k" ] && break; sleep 10; done
b=$(V 'md5sum /boot/system/add-ons/kernel/file_systems/bfs | cut -c1-8'); d=$(V 'ls /boot/system/packages | grep -c ^haiku_devel'); s=$(P 'qm listsnapshot 108' | grep -c t139-claude)
echo "after rollback: kernel $k (want d4292f36), bfs $b, devel $d, my snapshot left $s"
[ "$k" = d4292f36 ] && [ "$s" = 0 ] && rel "rolled back to stock 2732 (kernel d4292f36, bfs $b, haiku_devel $d), my snapshot t139-claude deleted, pre-base-update-claude kept. Next in the 108 queue: bfs-reset (18:53)." || echo "ROLLBACK CHECK FAILED, VM 108 still booked"
echo T139END
