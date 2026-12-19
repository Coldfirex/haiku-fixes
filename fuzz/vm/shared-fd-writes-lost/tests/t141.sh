# t141.sh (Windows side): laptop (real hardware, USB scratch disk), stock 3092 package with kernel + bfs replaced: main/main (control) vs fd-lock kernel + O_APPEND bfs; pwr; stock 3092 restored after
S=$SCRATCH; W=$S/lapn/b141; C=$SCRATCH0/t15585/COORDINATION.md
V() { timeout ${T:-30} sh $S/lap.sh "$1" < /dev/null 2>/dev/null; }
Vin() { timeout 120 sh $S/lap.sh "$1" 2>/dev/null; }
up() { sleep 90; for i in $(seq 1 80); do m=$(V 'ps | grep -c "[b]in/sleep 999998"'); case "$m" in 0) return 0;; esac; sleep 10; done; return 1; }
mark() { V "(nohup sleep 999998 > /dev/null 2>&1 &)"; echo "marker $(V 'ps | grep -c "[b]in/sleep 999998"')"; }
rel() { echo "- 2026-12-18 $(date +%H:%M) nvmm-audit (alan-be): LAPTOP RELEASED: $1" >> $C; }
k0=$(V 'md5sum /boot/system/kernel_x86_64 | cut -c1-8'); [ "$k0" = 088ec583 ] || { echo "NOT STOCK ($k0), stop"; exit 1; }
V 'df /boot' | grep -q usb && { echo "BOOT ON USB?? stop"; exit 1; }
V 'mkdir -p ~/b141/out'
for f in out/kernel.main out/kernel.fdpos out/bfs.main out/bfs.append out/bfs.s1658 out/bfs.sattr pw141.sh atgc141.sh symcheck.sh pwr.c atg.cpp; do Vin "cat > ~/b141/$f" < $W/$f; l=$(md5sum < $W/$f | cut -c1-8); r=$(V "md5sum < ~/b141/$f | cut -c1-8"); echo "copy $f: $l $r"; [ "$l" = "$r" ] || { echo "COPY FAILED, stop"; exit 1; }; done
for v in "main main" "fdpos append" "main s1658" "main sattr"; do set -- $v; s=$(V "bash ~/b141/symcheck.sh ~/b141/out/bfs.$2 ~/b141/out/kernel.$1"); echo "sym bfs.$2 on kernel.$1: $s"; echo "$s" | grep -q SYMOK || { echo "SYMBOLS MISSING, stop before any install"; exit 1; }; done
T=900 V 'cd ~/b141 && gcc -O2 -Wall -Wno-format-truncation -o pwr pwr.c -lpthread && g++ -O2 -Wall -o atg atg.cpp -lpthread && for v in "main main 9841 l1" "fdpos append 9842 l2" "main s1658 9843 l3" "main sattr 9844 l4"; do set -- $v; rm -rf d; mkdir d; package extract -C d ~/perf/pkg/haiku-r1~beta6_hrev60072_3092-1-x86_64.hpkg && cp out/kernel.$1 d/kernel_x86_64 && cp out/bfs.$2 d/add-ons/kernel/file_systems/bfs && sed -i "s/^\(version[[:space:]].*\)-[0-9]*\$/\1-$3/" d/.PackageInfo; package create -C d haiku-$4.hpkg > /dev/null 2>&1; echo "pkg $1 rc $? $(grep ^version d/.PackageInfo)"; done; rm -rf d; pkgman uninstall -y haiku_devel > /dev/null 2>&1; echo "devel left $(ls /boot/system/packages | grep -c ^haiku_devel)"'
for v in "main main l1 pw" "fdpos append l2 pw" "main s1658 l3 atgc" "main sattr l4 atgc"; do set -- $v; echo "== $(date +%T) install kernel.$1 + bfs.$2"; mark; T=300 V "pkgman install -y ~/b141/haiku-$3.hpkg 2>&1 | tail -1; sync; (sleep 1; shutdown -r) > /dev/null 2>&1 &"
 up || { echo "NOT BACK after $1 install: needs the user (boot menu, previous state)"; exit 1; }
 wk=$(md5sum < $W/out/kernel.$1 | cut -c1-8); k=$(V "md5sum /boot/system/kernel_x86_64 | cut -c1-8"); b=$(V "md5sum /boot/system/add-ons/kernel/file_systems/bfs | cut -c1-8"); wb=$(md5sum < $W/out/bfs.$2 | cut -c1-8)
 echo "$1: kernel $k (want $wk), bfs $b (want $wb)"; [ "$k" = "$wk" ] && [ "$b" = "$wb" ] || { echo "$1: WRONG BUILD, skip"; continue; }
 E=PWEND; [ $4 = atgc ] && E=ATGCEND; V "(nohup bash ~/b141/${4}141.sh > ~/b141/$4-$3.out 2>&1 &)"; for i in $(seq 1 90); do sleep 20; o=$(T=40 V "cat ~/b141/$4-$3.out"); [ -n "$o" ] && echo "$o" > $W/$4-$3.txt; grep -q -e "$E" -e REFUSED -e NOMOUNT $W/$4-$3.txt 2>/dev/null && break; done
 cat $W/$4-$3.txt | cut -c1-160; done
echo "== $(date +%T) restore stock"; mark; T=300 V "pkgman install -y ~/perf/pkg/haiku-r1~beta6_hrev60072_3092-1-x86_64.hpkg ~/perf/pkg/haiku_devel-r1~beta6_hrev60072_3092-1-x86_64.hpkg 2>&1 | tail -1; sync; (sleep 1; shutdown -r) > /dev/null 2>&1 &"
up || { echo "NOT BACK after restore: needs the user"; exit 1; }
k=$(V 'md5sum /boot/system/kernel_x86_64 | cut -c1-8'); b=$(V 'md5sum /boot/system/add-ons/kernel/file_systems/bfs | cut -c1-8'); d=$(V 'ls /boot/system/packages | grep -c ^haiku_devel'); p=$(V 'md5sum /boot/system/packages/haiku-r1* | cut -c1-8')
echo "after restore: kernel $k, bfs $b (want 444af93b), haiku pkg $p (want f58b8282), devel $d"
[ "$k" = 088ec583 ] && [ "$b" = 444af93b ] && [ "$p" = f58b8282 ] && rel "stock 3092 restored and booted (kernel 088ec583, bfs 444af93b, haiku package f58b8282, haiku_devel $d checked); ~/b141 left (test files). Results in hf fuzz/vm/shared-fd-writes-lost/ and fuzz/bfs/attr-read-growing/." || echo "RESTORE CHECK FAILED, laptop still booked"
echo T141END
