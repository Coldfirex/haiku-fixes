# t150.sh (Windows side): laptop (x86_64, real hardware, USB disk), checkfs entry report fix. l0 = kernel main 17bbcf27 + bfs main + stock
# disk-system add-on; l1 = kernel main + bfs fix + add-on from 535b0729ea (3092 source) + hunk; cr150.sh each, soak on l1; stock 3092 restored after.
S=$SCRATCH; W=$S/lapn/b150; C=$SCRATCH0/t15585/COORDINATION.md
V() { timeout ${T:-30} sh $S/lap.sh "$1" < /dev/null 2>/dev/null; }
Vin() { timeout 120 sh $S/lap.sh "$1" 2>/dev/null; }
up() { sleep 90; for i in $(seq 1 80); do m=$(V 'ps | grep -c "[b]in/sleep 999998"'); case "$m" in 0) return 0;; esac; sleep 10; done; return 1; }
mark() { V "(nohup sleep 999998 > /dev/null 2>&1 &)"; echo "marker $(V 'ps | grep -c "[b]in/sleep 999998"')"; }
rel() { echo "- 2026-12-19 $(date +%H:%M) nvmm-audit (alan-be): LAPTOP RELEASED: $1" >> $C; }
k0=$(V 'md5sum /boot/system/kernel_x86_64 | cut -c1-8'); [ "$k0" = 088ec583 ] || { echo "NOT STOCK ($k0), stop"; exit 1; }
V 'df /boot' | grep -q usb && { echo "BOOT ON USB?? stop"; exit 1; }
ds0=$(V 'md5sum /boot/system/add-ons/disk_systems/bfs | cut -c1-8'); echo "stock disk-system add-on $ds0"
V 'mkdir -p ~/b150/out'; for f in out/kernel.main out/bfs.main out/bfs.fix out/ds.535fix cr150.sh sn150.sh symcheck.sh; do Vin "cat > ~/b150/$f" < $W/$f; l=$(md5sum < $W/$f | cut -c1-8); r=$(V "md5sum < ~/b150/$f | cut -c1-8"); echo "copy $f: $l $r"; [ "$l" = "$r" ] || { echo "COPY FAILED, stop"; exit 1; }; done
for b in main fix; do s=$(V "bash ~/b150/symcheck.sh ~/b150/out/bfs.$b ~/b150/out/kernel.main"); echo "sym bfs.$b: $s"; echo "$s" | grep -q SYMOK || { echo "SYMBOLS MISSING, stop before any install"; exit 1; }; done
T=900 V 'cd ~/b150 && for v in "main 9852 l0" "fix 9853 l1"; do set -- $v; rm -rf d; mkdir d; package extract -C d ~/perf/pkg/haiku-r1~beta6_hrev60072_3092-1-x86_64.hpkg && [ -f d/add-ons/disk_systems/bfs ] && cp out/kernel.main d/kernel_x86_64 && cp out/bfs.$1 d/add-ons/kernel/file_systems/bfs && { [ $1 = main ] || cp out/ds.535fix d/add-ons/disk_systems/bfs; } && sed -i "s/^\(version[[:space:]].*\)-[0-9]*\$/\1-$2/" d/.PackageInfo; package create -C d haiku-$3.hpkg > /dev/null 2>&1; echo "pkg $3 rc $? $(grep ^version d/.PackageInfo)"; done; rm -rf d; pkgman uninstall -y haiku_devel > /dev/null 2>&1; echo "devel left $(ls /boot/system/packages | grep -c ^haiku_devel)"'
for v in "main l0" "fix l1"; do set -- $v; echo "== $(date +%T) install $2: kernel main + bfs $1"; mark; T=300 V "pkgman install -y ~/b150/haiku-$2.hpkg 2>&1 | tail -1; sync; (sleep 1; shutdown -r) > /dev/null 2>&1 &"
 up || { echo "NOT BACK after $2 install: needs the user (boot menu, previous state)"; exit 1; }
 wd=$ds0; [ $1 = fix ] && wd=$(md5sum < $W/out/ds.535fix | cut -c1-8); wk=$(md5sum < $W/out/kernel.main | cut -c1-8); wb=$(md5sum < $W/out/bfs.$1 | cut -c1-8)
 k=$(V "md5sum /boot/system/kernel_x86_64 | cut -c1-8"); b=$(V "md5sum /boot/system/add-ons/kernel/file_systems/bfs | cut -c1-8"); d=$(V "md5sum /boot/system/add-ons/disk_systems/bfs | cut -c1-8")
 echo "$2 loaded: kernel $k (want $wk), bfs $b (want $wb), disk system $d (want $wd)"; [ "$k" = "$wk" ] && [ "$b" = "$wb" ] && [ "$d" = "$wd" ] || { echo "$2: WRONG BUILD, skip"; continue; }
 T=300 V "bash ~/b150/cr150.sh" > $W/cr-$2.txt 2>&1; cat $W/cr-$2.txt | cut -c1-170
 [ $1 = fix ] && { V "(nohup bash ~/b150/sn150.sh > ~/b150/sn.out 2>&1 &)"; for i in $(seq 1 150); do sleep 20; o=$(T=40 V "cat ~/b150/sn.out"); [ -n "$o" ] && echo "$o" > $W/sn-$2.txt; grep -q -e SNEND -e REFUSED -e NOMOUNT $W/sn-$2.txt 2>/dev/null && break; done; cat $W/sn-$2.txt | cut -c1-170; }
done
echo "== $(date +%T) restore stock"; mark; T=300 V "pkgman install -y ~/perf/pkg/haiku-r1~beta6_hrev60072_3092-1-x86_64.hpkg ~/perf/pkg/haiku_devel-r1~beta6_hrev60072_3092-1-x86_64.hpkg 2>&1 | tail -1; sync; (sleep 1; shutdown -r) > /dev/null 2>&1 &"
up || { echo "NOT BACK after restore: needs the user"; exit 1; }
k=$(V 'md5sum /boot/system/kernel_x86_64 | cut -c1-8'); b=$(V 'md5sum /boot/system/add-ons/kernel/file_systems/bfs | cut -c1-8'); d=$(V 'ls /boot/system/packages | grep -c ^haiku_devel'); p=$(V 'md5sum /boot/system/packages/haiku-r1* | cut -c1-8')
echo "after restore: kernel $k, bfs $b (want 444af93b), haiku pkg $p (want f58b8282), devel $d"
[ "$k" = 088ec583 ] && [ "$b" = 444af93b ] && [ "$p" = f58b8282 ] && rel "stock 3092 restored and booted (kernel 088ec583, bfs 444af93b, haiku package f58b8282, haiku_devel $d checked); ~/b150 left (test files). Results in hf fuzz/bfs/checkfs-entry-name/." || echo "RESTORE CHECK FAILED, laptop still booked"
echo T150END
