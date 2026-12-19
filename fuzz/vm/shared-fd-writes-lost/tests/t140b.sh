# t140b.sh: resume of t140 after the c1 checkfs-during-atg panic (#1511 bug): build bfs + #1511 variants, finish c1 (nvme, soak), c2-c4 without atgc, c5/c6 = atgc on the #1511-stacked bfs; rollback as in t140.
S=$SCRATCH; W=$S/lapn/b140; C=$SCRATCH0/t15585/COORDINATION.md; IMG=/var/lib/vz/images/109/nvmm-nvme-test.raw
P() { timeout ${T:-120} ssh -i $HOME/.ssh/proxmox_root_ed25519 -o IdentitiesOnly=yes -o ConnectTimeout=10 root@HOST "$1" < /dev/null; }
V() { timeout ${T:-30} sh $S/v109.sh "$1" < /dev/null 2>/dev/null; }
Vin() { timeout 180 sh $S/v109.sh "$1" 2>/dev/null; }
up() { sleep 60; for i in $(seq 1 60); do m=$(V 'ps | grep -c "[b]in/sleep 999998"'); case "$m" in 0) return 0;; esac; sleep 10; done; return 1; }
mark() { V "(nohup sleep 999998 > /dev/null 2>&1 &)"; echo "marker $(V 'ps | grep -c "[b]in/sleep 999998"')"; }
rel() { echo "- 2026-12-18 $(date +%H:%M) nvmm-audit (alan-be): VM 109 RELEASED: $1" >> $C; }
run() { V "(nohup bash ~/b140/$1 > ~/b140/$2.out 2>&1 &)"; n=$(( $4 * 3 )); for i in $(seq 1 $n); do sleep 20; o=$(T=40 V "cat ~/b140/$2.out"); [ -n "$o" ] && echo "$o" > $W/$2.txt; grep -q "$3\|REFUSED\|NOMOUNT" $W/$2.txt 2>/dev/null && break; done
 grep -q "$3" $W/$2.txt 2>/dev/null || echo "$2: NO END MARKER after $4 min"; cat $W/$2.txt | cut -c1-170; }
k=$(V 'md5sum /boot/system/kernel_x86 | cut -c1-8'); b=$(V 'md5sum /boot/system/add-ons/kernel/file_systems/bfs | cut -c1-8'); echo "now: kernel $k bfs $b (c1 = 3e87b746 / 48125c53)"; [ "$k" = 3e87b746 ] || { echo "NOT ON c1, stop"; exit 1; }
P 'qm listsnapshot 109' | grep -q nvmm140-claude || { echo "MY SNAPSHOT MISSING, stop"; exit 1; }
for f in b140b.bundle b140b.sh; do Vin "cat > ~/b140/$f" < $W/$f; l=$(md5sum < $W/$f | cut -c1-8); r=$(V "md5sum < ~/b140/$f | cut -c1-8"); echo "copy $f: $l $r"; [ "$l" = "$r" ] || { echo "COPY FAILED, stop"; exit 1; }; done
echo "== $(date +%T) build #1511 variants"; V '(nohup bash ~/b140/b140b.sh > ~/b140/b140b.out 2>&1 &)'; for i in $(seq 1 120); do sleep 20; V 'cat ~/b140/b140b.out' > $W/b140b.out; grep -q "B140BEND\|APPLYFAILED\|BUILDFAILED" $W/b140b.out && break; done; cat $W/b140b.out | cut -c1-200
S5=1; grep -q B140BEND $W/b140b.out && ! grep -q "missing: \[[^]]" $W/b140b.out || { echo "1511 BUILD OR SYMBOLS NOT OK: no c5/c6"; S5=0; }
[ $S5 = 1 ] && T=900 V 'cd ~/b140; H=$(ls /boot/system/packages/haiku-r1*2732*x86_gcc2.hpkg); for v in "c5 1658s 9835" "c6 attrs 9836"; do set -- $v; rm -rf d; mkdir d; package extract -C d $H && cp out/kernel.main d/kernel_x86 && cp out/bfs.$2 d/add-ons/kernel/file_systems/bfs && cp out/nvme_disk.base d/add-ons/kernel/drivers/disk/nvme_disk && sed -i "s/^\(version[[:space:]].*\)-[0-9]*\$/\1-$3/" d/.PackageInfo && package create -C d haiku-$1.hpkg > /dev/null 2>&1; echo "pkg $1 rc $? $(grep ^version d/.PackageInfo)"; done; rm -rf d'
echo "== $(date +%T) c1 continued"; run nv140.sh nv-c1 NVEND 30; run sn140.sh sn-c1 SNEND 45; V "grep -c 'PANIC\|vm_page_fault\|kernel_debugger' /var/log/syslog" | sed "s/^/c1 (after reset) syslog panic lines: /"
cfg() { case $1 in c2) echo "fdpos attr fix";; c3) echo "main append base";; c4) echo "fdpos append fix";; c5) echo "main 1658s base";; c6) echo "main attrs base";; esac; }
L5="c2 c3 c4"; [ $S5 = 1 ] && L5="c2 c3 c4 c5 c6"
for c in $L5; do set -- $(cfg $c); echo "== $(date +%T) install $c: kernel $1, bfs $2, nvme_disk $3"; mark; T=300 V "pkgman install -y ~/b140/haiku-$c.hpkg 2>&1 | tail -1; sync; (sleep 1; shutdown -r) > /dev/null 2>&1 &"
 up || { echo "NOT BACK after $c install: rolling back"; break; }
 k=$(V "md5sum /boot/system/kernel_x86 | cut -c1-8"); b=$(V "md5sum /boot/system/add-ons/kernel/file_systems/bfs | cut -c1-8"); n=$(V "md5sum /boot/system/add-ons/kernel/drivers/disk/nvme_disk | cut -c1-8")
 wk=$(V "md5sum < ~/b140/out/kernel.$1 | cut -c1-8"); wb=$(V "md5sum < ~/b140/out/bfs.$2 | cut -c1-8"); wn=$(V "md5sum < ~/b140/out/nvme_disk.$3 | cut -c1-8")
 echo "$c loaded: kernel $k (want $wk), bfs $b (want $wb), nvme_disk $n (want $wn)"; [ -n "$k" ] && [ "$k" = "$wk" ] && [ "$b" = "$wb" ] && [ "$n" = "$wn" ] || { echo "$c: WRONG BUILD, skip"; continue; }
 case $c in c2|c3|c4) run pw140.sh pw-$c PWEND 25;; esac
 case $c in c2) run atg140.sh atg-$c ATGEND 15; run nv140.sh nv-$c NVEND 30;; esac
 case $c in c4) run sn140.sh sn-$c SNEND 45;; esac
 case $c in c5|c6) run atgc140.sh atgc-$c ATGCEND 25;; esac
 V "grep -c 'PANIC\|vm_page_fault\|kernel_debugger' /var/log/syslog" | sed "s/^/$c syslog panic lines: /" || echo "$c: VM NOT ANSWERING"; done
echo "== $(date +%T) rollback"; T=300 P "qm rollback 109 nvmm140-claude 2>&1 | tail -1; qm status 109; qm start 109 2>&1 | tail -1; sleep 5; qm delsnapshot 109 nvmm140-claude 2>&1 | tail -1; rm -f $IMG; qm listsnapshot 109; echo args lines: \$(qm config 109 | grep -c ^args); ls $IMG 2>&1 | tail -1"
sleep 90; for i in $(seq 1 30); do k=$(V 'md5sum /boot/system/kernel_x86 | cut -c1-8'); [ -n "$k" ] && break; sleep 10; done
b=$(V 'md5sum /boot/system/add-ons/kernel/file_systems/bfs | cut -c1-8'); d=$(V 'ls /boot/system/packages | grep -c _devel-r1'); s=$(P 'qm listsnapshot 109' | grep -c nvmm140-claude); a=$(P 'qm config 109 | grep -c ^args'); i=$(P "ls $IMG 2>/dev/null | wc -l")
echo "after rollback: kernel $k (want 5106ec28), bfs $b, devel $d, my snapshot left $s, args lines $a, image left $i"
[ "$k" = 5106ec28 ] && [ "$s" = 0 ] && [ "$a" = 0 ] && [ "$i" = 0 ] && rel "rolled back to stock 2732 (kernel_x86 5106ec28, bfs $b, devel packages $d), my snapshot nvmm140-claude deleted, NVMe args line and image removed, pre-base-update-claude kept." || echo "ROLLBACK CHECK FAILED, VM 109 still booked"
echo T140END
