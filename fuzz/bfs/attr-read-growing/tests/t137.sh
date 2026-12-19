# t137.sh (Windows side): laptop, main kernel 17bbcf27 + bfs with #1658 (control) and + the attribute fix: atg137, stock 3092 restored after
S=$SCRATCH; W=$S/lapn/b136; C=$SCRATCH0/t15585/COORDINATION.md
V() { timeout ${T:-30} sh $S/lap.sh "$1" < /dev/null 2>/dev/null; }
Vin() { timeout 120 sh $S/lap.sh "$1" 2>/dev/null; }
up() { sleep 90; for i in $(seq 1 80); do m=$(V 'ps | grep -c "[b]in/sleep 999998"'); case "$m" in 0) return 0;; esac; sleep 10; done; return 1; }
mark() { V "(nohup sleep 999998 > /dev/null 2>&1 &)"; echo "marker $(V 'ps | grep -c "[b]in/sleep 999998"')"; }
rel() { echo "- 2026-12-18 $(date +%H:%M) nvmm-audit (alan-be): LAPTOP RELEASED: $1" >> $C; }
k0=$(V 'md5sum /boot/system/kernel_x86_64 | cut -c1-8'); [ "$k0" = 088ec583 ] || { echo "NOT STOCK ($k0), stop"; exit 1; }
V 'df | grep -q usb/0/0 && echo MOUNTED' | grep -q MOUNTED && { echo "USB MOUNTED, stop"; exit 1; }
V 'mkdir -p ~/b136/out'
for f in out/kernel.main out/bfs.1658 out/bfs.attr atg137.sh symcheck.sh atg.cpp; do Vin "cat > ~/b136/$f" < $W/$f; l=$(md5sum < $W/$f | cut -c1-8); r=$(V "md5sum < ~/b136/$f | cut -c1-8"); echo "copy $f: $l $r"; [ "$l" = "$r" ] || { echo "COPY FAILED, stop"; exit 1; }; done
for v in 1658 attr; do s=$(V "bash ~/b136/symcheck.sh ~/b136/out/bfs.$v ~/b136/out/kernel.main"); echo "sym $v: $s"; echo "$s" | grep -q SYMOK || { echo "SYMBOLS MISSING, stop before any install"; exit 1; }; done
T=900 V 'cd ~/b136 && g++ -O2 -Wall -o atg atg.cpp -lpthread && for v in 1658 attr; do rm -rf d; mkdir d; package extract -C d ~/perf/pkg/haiku-r1~beta6_hrev60072_3092-1-x86_64.hpkg && cp out/kernel.main d/kernel_x86_64 && cp out/bfs.$v d/add-ons/kernel/file_systems/bfs && n=9816; [ $v = attr ] && n=9817; sed -i "s/^\(version[[:space:]].*\)-[0-9]*\$/\1-$n/" d/.PackageInfo; package create -C d haiku-$v.hpkg > /dev/null 2>&1; echo "pkg $v rc $? $(grep ^version d/.PackageInfo)"; done; rm -rf d; pkgman uninstall -y haiku_devel > /dev/null 2>&1; echo "devel left $(ls /boot/system/packages | grep -c ^haiku_devel)"'
for v in 1658 attr; do echo "== $(date +%T) install $v"; mark; T=300 V "pkgman install -y ~/b136/haiku-$v.hpkg 2>&1 | tail -1; sync; (sleep 1; shutdown -r) > /dev/null 2>&1 &"
 up || { echo "NOT BACK after $v install: needs the user (boot menu, previous state)"; exit 1; }
 wk=$(md5sum < $W/out/kernel.main | cut -c1-8); k=$(V "md5sum /boot/system/kernel_x86_64 | cut -c1-8"); b=$(V "md5sum /boot/system/add-ons/kernel/file_systems/bfs | cut -c1-8"); wb=$(md5sum < $W/out/bfs.$v | cut -c1-8)
 echo "$v: kernel $k (want $wk), bfs $b (want $wb)"; [ "$k" = "$wk" ] && [ "$b" = "$wb" ] || { echo "$v: WRONG BUILD, skip"; continue; }
 V "(nohup bash ~/b136/atg137.sh > ~/b136/atg-$v.out 2>&1 &)"; for i in $(seq 1 90); do sleep 20; o=$(T=40 V "cat ~/b136/atg-$v.out"); [ -n "$o" ] && echo "$o" > $W/atg-$v.txt; grep -q "ATGEND\|REFUSED\|NOMOUNT" $W/atg-$v.txt 2>/dev/null && break; done
 cat $W/atg-$v.txt | cut -c1-160; done
echo "== $(date +%T) restore stock"; mark; T=300 V "pkgman install -y ~/perf/pkg/haiku-r1~beta6_hrev60072_3092-1-x86_64.hpkg ~/perf/pkg/haiku_devel-r1~beta6_hrev60072_3092-1-x86_64.hpkg 2>&1 | tail -1; sync; (sleep 1; shutdown -r) > /dev/null 2>&1 &"
up || { echo "NOT BACK after restore: needs the user"; exit 1; }
k=$(V 'md5sum /boot/system/kernel_x86_64 | cut -c1-8'); b=$(V 'md5sum /boot/system/add-ons/kernel/file_systems/bfs | cut -c1-8'); d=$(V 'ls /boot/system/packages | grep -c ^haiku_devel'); p=$(V 'md5sum /boot/system/packages/haiku-r1* | cut -c1-8')
echo "after restore: kernel $k, bfs $b (want 444af93b), haiku pkg $p (want f58b8282), devel $d"
[ "$k" = 088ec583 ] && [ "$b" = 444af93b ] && [ "$p" = f58b8282 ] && rel "stock 3092 restored and booted (kernel 088ec583, bfs 444af93b, haiku package f58b8282, haiku_devel $d checked); ~/b136 left (test files). Results in hf fuzz/bfs/attr-read-growing/." || echo "RESTORE CHECK FAILED, laptop still booked"
echo T137END
