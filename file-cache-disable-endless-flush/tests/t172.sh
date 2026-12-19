# t172.sh (Windows side): laptop: vm-write-error-alone A/B on the USB disk, rerun of t170 with 2048 extents, run in the background and polled. stock 3092: we1.sh fsync; m = kernel main 0c089b9d + bfs main
# 83642875: we1.sh fsync (no O_NOCACHE: the unfixed loop can't be stopped and could hang the restart); we = kernel main + fix eb134d35
# + bfs main: we1.sh full. Stock 3092 restored after.
S=$SCRATCH; W=$S/lapn/b170; C=$SCRATCH0/t15585/COORDINATION.md
V() { timeout ${T:-30} sh $S/lap.sh "$1" < /dev/null 2>/dev/null; }
Vin() { timeout 120 sh $S/lap.sh "$1" 2>/dev/null; }
up() { sleep 90; for i in $(seq 1 80); do m=$(V 'ps | grep -c "[b]in/sleep 999998"'); case "$m" in 0) return 0;; esac; sleep 10; done; return 1; }
mark() { V "(nohup sleep 999998 > /dev/null 2>&1 &)"; echo "marker $(V 'ps | grep -c "[b]in/sleep 999998"')"; }
rel() { echo "- 2026-12-19 $(date +%H:%M) nvmm-audit (alan-be): LAPTOP RELEASED: $1" >> $C; }
run() { V "(nohup bash ~/b170/we1.sh /dev/disk/usb/0/0/raw $2 2048 > ~/b170/r-$1.out 2>&1 &)"; for i in $(seq 1 180); do sleep 20; o=$(T=40 V "cat ~/b170/r-$1.out"); [ -n "$o" ] && echo "$o" | grep -v "nodes processed" > $W/run2-$1.txt; grep -q "WE1END\|NOMOUNT\|REFUSED" $W/run2-$1.txt 2>/dev/null && break; done; grep -q WE1END $W/run2-$1.txt || echo "$1: NO END MARKER"; cut -c1-170 $W/run2-$1.txt; }
k0=$(V 'md5sum /boot/system/kernel_x86_64 | cut -c1-8'); [ "$k0" = 088ec583 ] || { echo "NOT STOCK ($k0), stop"; exit 1; }
V 'df /boot' | grep -q usb && { echo "BOOT ON USB?? stop"; exit 1; }
V 'rm -rf ~/b170; mkdir -p ~/b170/out'; for f in out/kernel.m out/kernel.we out/bfs.main symcheck.sh we1.sh frag.c ncopen.c; do tr -d '\r' < $W/$f > /dev/null; Vin "cat > ~/b170/$f" < $W/$f; l=$(md5sum < $W/$f | cut -c1-8); r=$(V "md5sum < ~/b170/$f | cut -c1-8"); echo "copy $f: $l $r"; [ -n "$l" ] && [ "$l" = "$r" ] || { echo "COPY FAILED, stop"; exit 1; }; done
V 'cd ~/b170 && gcc -O1 -o frag frag.c && gcc -O1 -o ncopen ncopen.c && echo "tools built"'
for k in m we; do s=$(V "bash ~/b170/symcheck.sh ~/b170/out/bfs.main ~/b170/out/kernel.$k"); echo "sym bfs.main on kernel.$k: $s"; echo "$s" | grep -q SYMOK || { echo "SYMBOLS MISSING, stop before any install"; exit 1; }; done
echo "== $(date +%T) stock run (kernel 088ec583, bfs 444af93b), we1.sh fsync"; run stock fsync
T=900 V 'cd ~/b170 && for v in "m 9872" "we 9873"; do set -- $v; rm -rf d; mkdir d; package extract -C d ~/perf/pkg/haiku-r1~beta6_hrev60072_3092-1-x86_64.hpkg && [ -f d/kernel_x86_64 ] && cp out/kernel.$1 d/kernel_x86_64 && cp out/bfs.main d/add-ons/kernel/file_systems/bfs && sed -i "s/^\(version[[:space:]].*\)-[0-9]*\$/\1-$2/" d/.PackageInfo && package create -C d haiku-$1.hpkg > /dev/null 2>&1; echo "pkg $1 rc $? $(grep ^version d/.PackageInfo)"; done; rm -rf d; pkgman uninstall -y haiku_devel > /dev/null 2>&1; echo "devel left $(ls /boot/system/packages | grep -c ^haiku_devel)"'
for v in "m fsync" "we full"; do set -- $v; echo "== $(date +%T) install $1: kernel.$1 + bfs main"; mark; T=300 V "pkgman install -y ~/b170/haiku-$1.hpkg 2>&1 | tail -1; sync; (sleep 1; shutdown -r) > /dev/null 2>&1 &"
 up || { echo "NOT BACK after $1 install: needs the user (boot menu, previous state)"; exit 1; }
 wk=$(md5sum < $W/out/kernel.$1 | cut -c1-8); wb=$(md5sum < $W/out/bfs.main | cut -c1-8)
 k=$(V "md5sum /boot/system/kernel_x86_64 | cut -c1-8"); b=$(V "md5sum /boot/system/add-ons/kernel/file_systems/bfs | cut -c1-8")
 echo "$1 loaded: kernel $k (want $wk), bfs $b (want $wb)"; [ -n "$k" ] && [ "$k" = "$wk" ] && [ "$b" = "$wb" ] || { echo "$1: WRONG BUILD, skip"; continue; }
 run $1 $2
 V "grep -c 'PANIC\|vm_page_fault\|kernel_debugger' /var/log/syslog" | sed "s/^/$1 syslog panic lines: /" || echo "$1: LAPTOP NOT ANSWERING"
done
echo "== $(date +%T) restore stock"; mark; T=300 V "pkgman install -y ~/perf/pkg/haiku-r1~beta6_hrev60072_3092-1-x86_64.hpkg ~/perf/pkg/haiku_devel-r1~beta6_hrev60072_3092-1-x86_64.hpkg 2>&1 | tail -1; sync; (sleep 1; shutdown -r) > /dev/null 2>&1 &"
up || { echo "NOT BACK after restore: needs the user"; exit 1; }
k=$(V 'md5sum /boot/system/kernel_x86_64 | cut -c1-8'); b=$(V 'md5sum /boot/system/add-ons/kernel/file_systems/bfs | cut -c1-8'); d=$(V 'ls /boot/system/packages | grep -c ^haiku_devel'); p=$(V 'md5sum /boot/system/packages/haiku-r1* | cut -c1-8')
echo "after restore: kernel $k, bfs $b (want 444af93b), haiku pkg $p (want f58b8282), devel $d"
[ "$k" = 088ec583 ] && [ "$b" = 444af93b ] && [ "$p" = f58b8282 ] && rel "stock 3092 restored and booted (kernel 088ec583, bfs 444af93b, haiku package f58b8282, haiku_devel $d checked); ~/b170 left (test files). t172 done (vm write error report)." || echo "RESTORE CHECK FAILED, laptop still booked"
echo T172END
