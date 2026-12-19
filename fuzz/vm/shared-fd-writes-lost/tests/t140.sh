# t140.sh (Windows side): VM 109 (x86_gcc2 + x86, stock 2732): 32-bit runs of the fd position lock, BFS O_APPEND fix, attribute fix (+ checkfs
# during attribute growth) and nvme_disk fix. Own snapshot nvmm140-claude FIRST (it also holds the config without the NVMe args line);
# a 5 GiB sparse NVMe image + args line added after it, cold restart; build on the VM; 4 test packages; rollback, start, delete snapshot + image.
S=$SCRATCH; W=$S/lapn/b140; C=$SCRATCH0/t15585/COORDINATION.md; IMG=/var/lib/vz/images/109/nvmm-nvme-test.raw
P() { timeout ${T:-120} ssh -i $HOME/.ssh/proxmox_root_ed25519 -o IdentitiesOnly=yes -o ConnectTimeout=10 root@HOST "$1" < /dev/null; }
V() { timeout ${T:-30} sh $S/v109.sh "$1" < /dev/null 2>/dev/null; }
Vin() { timeout 180 sh $S/v109.sh "$1" 2>/dev/null; }
up() { sleep 60; for i in $(seq 1 60); do m=$(V 'ps | grep -c "[b]in/sleep 999998"'); case "$m" in 0) return 0;; esac; sleep 10; done; return 1; }
mark() { V "(nohup sleep 999998 > /dev/null 2>&1 &)"; echo "marker $(V 'ps | grep -c "[b]in/sleep 999998"')"; }
rel() { echo "- 2026-12-18 $(date +%H:%M) nvmm-audit (alan-be): VM 109 RELEASED: $1" >> $C; }
run() { V "(nohup bash ~/b140/$1 > ~/b140/$2.out 2>&1 &)"; n=$(( $4 * 3 )); for i in $(seq 1 $n); do sleep 20; o=$(T=40 V "cat ~/b140/$2.out"); [ -n "$o" ] && echo "$o" > $W/$2.txt; grep -q "$3\|REFUSED\|NOMOUNT" $W/$2.txt 2>/dev/null && break; done
 grep -q "$3" $W/$2.txt 2>/dev/null || echo "$2: NO END MARKER after $4 min"; cat $W/$2.txt | cut -c1-170; }
k0=$(V 'md5sum /boot/system/kernel_x86 | cut -c1-8'); echo "stock kernel_x86 $k0"; [ "$k0" = 5106ec28 ] || { echo "NOT THE EXPECTED STOCK ($k0), stop"; exit 1; }
P 'qm listsnapshot 109' | grep -q "jr-claude\|nvmm140-claude" && { P 'qm listsnapshot 109'; echo "OTHER/OLD SNAPSHOT PRESENT, stop"; exit 1; }
[ "$(P 'qm config 109 | grep -c ^args')" = 0 ] || { echo "VM 109 ALREADY HAS AN ARGS LINE, stop"; exit 1; }
V sync; P 'qm snapshot 109 nvmm140-claude --description "nvmm-audit (alan-be) t140 32-bit tests; holds the config without the NVMe args line; delete after"'; P 'qm listsnapshot 109' | grep -q nvmm140-claude || { echo "NO SNAPSHOT, stop"; exit 1; }
P "[ -e $IMG ] && echo EXISTS || { truncate -s 5G $IMG && qm set 109 --args '-drive file=$IMG,if=none,id=nvmtest,format=raw -device nvme,serial=nvmtest02,drive=nvmtest' && qm config 109 | grep ^args; }"
echo "== $(date +%T) cold restart for the NVMe disk"; V '(sleep 1; shutdown) > /dev/null 2>&1 &'; for i in $(seq 1 30); do sleep 10; P 'qm status 109' | grep -q stopped && break; done; P 'qm status 109 | grep -q stopped || qm stop 109; qm start 109; qm status 109'
sleep 90; for i in $(seq 1 30); do V true && break; sleep 10; done; V 'ls /dev/disk/nvme/0/raw && md5sum /boot/system/kernel_x86 | cut -c1-8' || { echo "NO NVMe DISK OR VM NOT UP"; }
V 'mkdir -p ~/b140'; for f in b140.bundle gcc15.patch b140.sh atg.cpp pwr.c pw140.sh atg140.sh atgc140.sh nv140.sh sn140.sh symcheck.sh; do Vin "cat > ~/b140/$f" < $W/$f; l=$(md5sum < $W/$f | cut -c1-8); r=$(V "md5sum < ~/b140/$f | cut -c1-8"); echo "copy $f: $l $r"; [ "$l" = "$r" ] || { echo "COPY FAILED"; BAD=1; }; done
[ -z "$BAD" ] && { echo "== $(date +%T) build"; V '(nohup bash ~/b140/b140.sh > ~/b140/b140.out 2>&1 &)'; for i in $(seq 1 270); do sleep 20; V 'cat ~/b140/b140.out' > $W/b140.out; grep -q "B140END\|APPLYFAILED\|BUILDFAILED\|COPYFAILED" $W/b140.out && break; done; grep -v "^+" $W/b140.out | cut -c1-200; }
grep -q B140END $W/b140.out 2>/dev/null && ! grep -q "missing: \[[^]]" $W/b140.out || { echo "BUILD OR SYMBOLS NOT OK: no installs"; NOINST=1; }
[ -z "$NOINST" ] && T=900 V 'cd ~/b140; H=$(ls /boot/system/packages/haiku-r1*2732*x86_gcc2.hpkg); md5sum $H | cut -c1-8
 mk() { rm -rf d; mkdir d; package extract -C d $H && [ -f d/add-ons/kernel/drivers/disk/nvme_disk ] && [ -f d/kernel_x86 ] || { echo "PATHS NOT IN PACKAGE"; return 1; }; cp out/kernel.$2 d/kernel_x86 && cp out/bfs.$3 d/add-ons/kernel/file_systems/bfs && cp out/nvme_disk.$4 d/add-ons/kernel/drivers/disk/nvme_disk && sed -i "s/^\(version[[:space:]].*\)-[0-9]*\$/\1-$5/" d/.PackageInfo && package create -C d haiku-$1.hpkg > /dev/null 2>&1; echo "pkg $1 rc $? $(grep ^version d/.PackageInfo)"; }
 mk c1 main 1658 base 9831; mk c2 fdpos attr fix 9832; mk c3 main append base 9833; mk c4 fdpos append fix 9834; rm -rf d; pkgman uninstall -y haiku_devel haiku_x86_devel > /dev/null 2>&1; echo "devel left $(ls /boot/system/packages | grep -c _devel-r1)"'
cfg() { case $1 in c1) echo "main 1658 base";; c2) echo "fdpos attr fix";; c3) echo "main append base";; c4) echo "fdpos append fix";; esac; }
[ -z "$NOINST" ] && for c in c1 c2 c3 c4; do set -- $(cfg $c); echo "== $(date +%T) install $c: kernel $1, bfs $2, nvme_disk $3"; mark; T=300 V "pkgman install -y ~/b140/haiku-$c.hpkg 2>&1 | tail -1; sync; (sleep 1; shutdown -r) > /dev/null 2>&1 &"
 up || { echo "NOT BACK after $c install: rolling back"; break; }
 k=$(V "md5sum /boot/system/kernel_x86 | cut -c1-8"); b=$(V "md5sum /boot/system/add-ons/kernel/file_systems/bfs | cut -c1-8"); n=$(V "md5sum /boot/system/add-ons/kernel/drivers/disk/nvme_disk | cut -c1-8")
 wk=$(V "md5sum < ~/b140/out/kernel.$1 | cut -c1-8"); wb=$(V "md5sum < ~/b140/out/bfs.$2 | cut -c1-8"); wn=$(V "md5sum < ~/b140/out/nvme_disk.$3 | cut -c1-8")
 echo "$c loaded: kernel $k (want $wk), bfs $b (want $wb), nvme_disk $n (want $wn)"; [ -n "$k" ] && [ "$k" = "$wk" ] && [ "$b" = "$wb" ] && [ "$n" = "$wn" ] || { echo "$c: WRONG BUILD, skip"; continue; }
 run pw140.sh pw-$c PWEND 25
 case $c in c1|c2) run atg140.sh atg-$c ATGEND 15; run atgc140.sh atgc-$c ATGCEND 25; run nv140.sh nv-$c NVEND 30;; esac
 case $c in c1|c4) run sn140.sh sn-$c SNEND 45;; esac
 V "grep -c 'PANIC\|vm_page_fault\|kernel_debugger' /var/log/syslog" | sed "s/^/$c syslog panic lines: /"; done
echo "== $(date +%T) rollback"; T=300 P "qm rollback 109 nvmm140-claude 2>&1 | tail -1; qm status 109; qm start 109 2>&1 | tail -1; sleep 5; qm delsnapshot 109 nvmm140-claude 2>&1 | tail -1; rm -f $IMG; qm listsnapshot 109; echo args lines: \$(qm config 109 | grep -c ^args); ls $IMG 2>&1 | tail -1"
sleep 90; for i in $(seq 1 30); do k=$(V 'md5sum /boot/system/kernel_x86 | cut -c1-8'); [ -n "$k" ] && break; sleep 10; done
b=$(V 'md5sum /boot/system/add-ons/kernel/file_systems/bfs | cut -c1-8'); d=$(V 'ls /boot/system/packages | grep -c _devel-r1'); s=$(P 'qm listsnapshot 109' | grep -c nvmm140-claude); a=$(P 'qm config 109 | grep -c ^args'); i=$(P "ls $IMG 2>/dev/null | wc -l")
echo "after rollback: kernel $k (want 5106ec28), bfs $b, devel $d, my snapshot left $s, args lines $a, image left $i"
[ "$k" = 5106ec28 ] && [ "$s" = 0 ] && [ "$a" = 0 ] && [ "$i" = 0 ] && rel "rolled back to stock 2732 (kernel_x86 5106ec28, bfs $b, devel packages $d), my snapshot nvmm140-claude deleted, NVMe args line and image removed, pre-base-update-claude kept." || echo "ROLLBACK CHECK FAILED, VM 109 still booked"
echo T140END
