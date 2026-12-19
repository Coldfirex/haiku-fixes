# t165.sh (Windows side): laptop: why ftr failed on the FIXED kernel in t161 b (random bytes, ftr on the NVMe boot disk, bfs main without
# #1658). d = kernel fc92 ded64162 + bfs main 83642875: ftr on a zeroed BFS on the USB disk; e = kernel fc92 + bfs.1658 e44eea63: ftr on the boot disk. hogs2 marks old memory 0x01. Stock restored after.
S=$SCRATCH; W=$S/lapn/b161; C=$SCRATCH0/t15585/COORDINATION.md
V() { timeout ${T:-30} sh $S/lap.sh "$1" < /dev/null 2>/dev/null; }
Vin() { timeout 120 sh $S/lap.sh "$1" 2>/dev/null; }
up() { sleep 90; for i in $(seq 1 80); do m=$(V 'ps | grep -c "[b]in/sleep 999998"'); case "$m" in 0) return 0;; esac; sleep 10; done; return 1; }
mark() { V "(nohup sleep 999998 > /dev/null 2>&1 &)"; echo "marker $(V 'ps | grep -c "[b]in/sleep 999998"')"; }
rel() { echo "- 2026-12-19 $(date +%H:%M) nvmm-audit (alan-be): LAPTOP RELEASED: $1" >> $C; }
k0=$(V 'md5sum /boot/system/kernel_x86_64 | cut -c1-8'); [ "$k0" = 088ec583 ] || { echo "NOT STOCK ($k0), stop"; exit 1; }
V 'df /boot' | grep -q usb && { echo "BOOT ON USB?? stop"; exit 1; }
V 'mkdir -p ~/b161/out'; for f in out/kernel.fc92 out/bfs.main out/bfs.1658 symcheck.sh hogs.c hogs2.c ftr.cpp ft165.sh; do Vin "cat > ~/b161/$f" < $W/$f; l=$(md5sum < $W/$f | cut -c1-8); r=$(V "md5sum < ~/b161/$f | cut -c1-8"); echo "copy $f: $l $r"; [ -n "$l" ] && [ "$l" = "$r" ] || { echo "COPY FAILED, stop"; exit 1; }; done
for k in main 1658; do s=$(V "bash ~/b161/symcheck.sh ~/b161/out/bfs.$k ~/b161/out/kernel.fc92"); echo "sym bfs.$k on kernel.fc92: $s"; echo "$s" | grep -q SYMOK || { echo "SYMBOLS MISSING, stop before any install"; exit 1; }; done
o=$(T=300 V 'cd ~/b161 && gcc -O2 -DNCAP=2000 -o hogs2 hogs2.c && g++ -Wall -O2 -o ftr ftr.cpp && echo BUILT'); echo "test programs: $o"; echo "$o" | grep -q BUILT || { echo "TESTS NOT BUILT, stop"; exit 1; }
T=900 V 'cd ~/b161 && for v in "fc92 9865 d main" "fc92 9866 e 1658"; do set -- $v; rm -rf d; mkdir d; package extract -C d ~/perf/pkg/haiku-r1~beta6_hrev60072_3092-1-x86_64.hpkg && [ -f d/kernel_x86_64 ] && cp out/kernel.$1 d/kernel_x86_64 && cp out/bfs.$4 d/add-ons/kernel/file_systems/bfs && sed -i "s/^\(version[[:space:]].*\)-[0-9]*\$/\1-$2/" d/.PackageInfo && package create -C d haiku-$3.hpkg > /dev/null 2>&1; echo "pkg $3 rc $? $(grep ^version d/.PackageInfo)"; done; rm -rf d; pkgman uninstall -y haiku_devel > /dev/null 2>&1; echo "devel left $(ls /boot/system/packages | grep -c ^haiku_devel)"'
for v in "fc92 d main" "fc92 e 1658"; do set -- $v; echo "== $(date +%T) install $2: kernel $1 + bfs $3"; mark; T=300 V "pkgman install -y ~/b161/haiku-$2.hpkg 2>&1 | tail -1; sync; (sleep 1; shutdown -r) > /dev/null 2>&1 &"
 up || { echo "NOT BACK after $2 install: needs the user (boot menu, previous state)"; exit 1; }
 wk=$(md5sum < $W/out/kernel.$1 | cut -c1-8); wb=$(md5sum < $W/out/bfs.$3 | cut -c1-8)
 k=$(V "md5sum /boot/system/kernel_x86_64 | cut -c1-8"); b=$(V "md5sum /boot/system/add-ons/kernel/file_systems/bfs | cut -c1-8")
 echo "$2 loaded: kernel $k (want $wk), bfs $b (want $wb)"; [ -n "$k" ] && [ "$k" = "$wk" ] && [ "$b" = "$wb" ] || { echo "$2: WRONG BUILD, skip"; continue; }
 R="ft165.sh boot"; [ $2 = d ] && R="ft165.sh usb /dev/disk/usb/0/0/raw"; V "(nohup bash ~/b161/$R > ~/b161/run-$2.out 2>&1 &)"; for i in $(seq 1 150); do sleep 20; o=$(T=40 V "cat ~/b161/run-$2.out"); [ -n "$o" ] && echo "$o" > $W/run-$2.txt; grep -q "RUNEND\|NOT BUILT\|FT165END\|ALL-END\|REFUSED\|NOMOUNT\|mkfs failed" $W/run-$2.txt 2>/dev/null && break; done
 grep -q "FT165END" $W/run-$2.txt || echo "$2: NO END MARKER"; cat $W/run-$2.txt | cut -c1-170
 V "grep -c 'PANIC\|vm_page_fault\|kernel_debugger' /var/log/syslog" | sed "s/^/$2 syslog panic lines: /" || echo "$2: LAPTOP NOT ANSWERING"
done
echo "== $(date +%T) restore stock"; mark; T=300 V "pkgman install -y ~/perf/pkg/haiku-r1~beta6_hrev60072_3092-1-x86_64.hpkg ~/perf/pkg/haiku_devel-r1~beta6_hrev60072_3092-1-x86_64.hpkg 2>&1 | tail -1; sync; (sleep 1; shutdown -r) > /dev/null 2>&1 &"
up || { echo "NOT BACK after restore: needs the user"; exit 1; }
k=$(V 'md5sum /boot/system/kernel_x86_64 | cut -c1-8'); b=$(V 'md5sum /boot/system/add-ons/kernel/file_systems/bfs | cut -c1-8'); d=$(V 'ls /boot/system/packages | grep -c ^haiku_devel'); p=$(V 'md5sum /boot/system/packages/haiku-r1* | cut -c1-8')
echo "after restore: kernel $k, bfs $b (want 444af93b), haiku pkg $p (want f58b8282), devel $d"
[ "$k" = 088ec583 ] && [ "$b" = 444af93b ] && [ "$p" = f58b8282 ] && rel "stock 3092 restored and booted (kernel 088ec583, bfs 444af93b, haiku package f58b8282, haiku_devel $d checked); ~/b161 left (test files). t165 done. Results in hf fuzz/vm/file-cache-short-read/." || echo "RESTORE CHECK FAILED, laptop still booked"
echo T165END
