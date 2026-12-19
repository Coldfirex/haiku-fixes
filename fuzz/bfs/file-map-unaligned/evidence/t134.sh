# t134.sh (Windows side): laptop, main kernel + bfs from main (control) and main + #1492: direct132 shrinkstress, stock restored after
S=$SCRATCH; W=$S/lapn/b133; C=$SCRATCH0/t15585/COORDINATION.md
V() { timeout ${T:-30} sh $S/lap.sh "$1" < /dev/null 2>/dev/null; }
Vin() { timeout 120 sh $S/lap.sh "$1" 2>/dev/null; }
up() { sleep 90; for i in $(seq 1 80); do m=$(V 'ps | grep -c "[b]in/sleep 999998"'); case "$m" in 0) return 0;; esac; sleep 10; done; return 1; }
mark() { V "(nohup sleep 999998 > /dev/null 2>&1 &)"; echo "marker $(V 'ps | grep -c "[b]in/sleep 999998"')"; }
rel() { echo "- 2026-12-18 $(date +%H:%M) nvmm-audit (alan-be): LAPTOP RELEASED: $1" >> $C; }
k0=$(V 'md5sum /boot/system/kernel_x86_64 | cut -c1-8'); [ "$k0" = d4292f36 ] || { echo "NOT STOCK ($k0), stop"; exit 1; }
V 'df | grep -q usb/0/0 && echo MOUNTED' | grep -q MOUNTED && { echo "USB MOUNTED, stop"; exit 1; }
V 'mkdir -p ~/b133/out; cp ~/b132/shrinkstress ~/b133/'
for f in out/kernel.main out/bfs.main out/bfs.1492 direct132.sh symcheck.sh; do Vin "cat > ~/b133/$f" < $W/$f; l=$(md5sum < $W/$f | cut -c1-8); r=$(V "md5sum < ~/b133/$f | cut -c1-8"); echo "copy $f: $l $r"; [ "$l" = "$r" ] || { echo "COPY FAILED, stop"; exit 1; }; done
for v in main 1492; do s=$(V "bash ~/b133/symcheck.sh ~/b133/out/bfs.$v ~/b133/out/kernel.main"); echo "sym $v: $s"; echo "$s" | grep -q SYMOK || { echo "SYMBOLS MISSING, stop before any install"; exit 1; }; done
T=900 V 'cd ~/b133 && for v in main 1492; do rm -rf d; mkdir d; package extract -C d ~/perf/pkg/haiku-r1~beta6_hrev60072_2732-1-x86_64.hpkg && cp out/kernel.main d/kernel_x86_64 && cp out/bfs.$v d/add-ons/kernel/file_systems/bfs && n=9814; [ $v = 1492 ] && n=9815; sed -i "s/^\(version[[:space:]].*\)-[0-9]*\$/\1-$n/" d/.PackageInfo; package create -C d haiku-$v.hpkg > /dev/null 2>&1; echo "pkg $v rc $? $(grep ^version d/.PackageInfo)"; done; rm -rf d; pkgman uninstall -y haiku_devel > /dev/null 2>&1; echo "devel left $(ls /boot/system/packages | grep -c ^haiku_devel)"'
for v in main 1492; do echo "== $(date +%T) install $v"; mark; T=300 V "pkgman install -y ~/b133/haiku-$v.hpkg 2>&1 | tail -1; sync; (sleep 1; shutdown -r) > /dev/null 2>&1 &"
 up || { echo "NOT BACK after $v install: needs the user (boot menu, previous state)"; exit 1; }
 wk=$(md5sum < $W/out/kernel.main | cut -c1-8); k=$(V "md5sum /boot/system/kernel_x86_64 | cut -c1-8"); b=$(V "md5sum /boot/system/add-ons/kernel/file_systems/bfs | cut -c1-8"); wb=$(md5sum < $W/out/bfs.$v | cut -c1-8)
 echo "$v: kernel $k (want $wk), bfs $b (want $wb)"; [ "$k" = "$wk" ] && [ "$b" = "$wb" ] || { echo "$v: WRONG BUILD, skip"; continue; }
 V "(nohup bash ~/b133/direct132.sh > ~/b133/direct-$v.out 2>&1 &)"; for i in $(seq 1 90); do sleep 20; o=$(T=40 V "cat ~/b133/direct-$v.out"); [ -n "$o" ] && echo "$o" > $W/direct-$v.txt; grep -q "DIRECTEND\|REFUSED\|NOMOUNT" $W/direct-$v.txt 2>/dev/null && break; done
 cat $W/direct-$v.txt | cut -c1-160; done
echo "== $(date +%T) restore stock"; mark; T=300 V "pkgman install -y ~/perf/pkg/haiku-r1~beta6_hrev60072_2732-1-x86_64.hpkg ~/b132/haiku_devel-r1~beta6_hrev60072_2732-1-x86_64.hpkg 2>&1 | tail -1; sync; (sleep 1; shutdown -r) > /dev/null 2>&1 &"
up || { echo "NOT BACK after restore: needs the user"; exit 1; }
k=$(V 'md5sum /boot/system/kernel_x86_64 | cut -c1-8'); b=$(V 'md5sum /boot/system/add-ons/kernel/file_systems/bfs | cut -c1-8'); d=$(V 'ls /boot/system/packages | grep -c ^haiku_devel'); p=$(V 'md5sum /boot/system/packages/haiku-r1* | cut -c1-8')
echo "after restore: kernel $k, bfs $b (want e4be21fa), haiku pkg $p (want 024ecd19), devel $d"
[ "$k" = d4292f36 ] && [ "$b" = e4be21fa ] && [ "$p" = 024ecd19 ] && rel "stock 2732 restored and booted (kernel d4292f36, bfs e4be21fa, haiku package 024ecd19, haiku_devel $d checked); ~/b132 ~/b133 left (test files). USB disk holds a scratch BFS volume. Results in hf fuzz/bfs/image-io-deadlock/README.md." || echo "RESTORE CHECK FAILED, laptop still booked"
echo T134END
