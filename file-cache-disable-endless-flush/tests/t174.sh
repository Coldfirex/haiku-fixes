# t174.sh (Windows side): laptop: regression soak for vm-write-error-alone on the USB disk (working disk). we = kernel.we eb134d35 + bfs
# main 83642875: so1.sh 1800 s; m = kernel.m 0c089b9d + bfs main: so1.sh 600 s. fsync()/msync() racing truncates must stay error-free.
# Stock 3092 restored after.
S=$SCRATCH; W=$S/lapn/b170; C=$SCRATCH0/t15585/COORDINATION.md
V() { timeout ${T:-30} sh $S/lap.sh "$1" < /dev/null 2>/dev/null; }
Vin() { timeout 120 sh $S/lap.sh "$1" 2>/dev/null; }
up() { sleep 90; for i in $(seq 1 80); do m=$(V 'ps | grep -c "[b]in/sleep 999998"'); case "$m" in 0) return 0;; esac; sleep 10; done; return 1; }
mark() { V "(nohup sleep 999998 > /dev/null 2>&1 &)"; echo "marker $(V 'ps | grep -c "[b]in/sleep 999998"')"; }
rel() { echo "- 2026-12-19 $(date +%H:%M) nvmm-audit (alan-be): LAPTOP RELEASED: $1" >> $C; }
run() { V "(nohup bash ~/b170/so1.sh /dev/disk/usb/0/0/raw $2 > ~/b170/so-$1.out 2>&1 &)"; for i in $(seq 1 $(( $2 / 20 + 60 ))); do sleep 20; o=$(T=40 V "cat ~/b170/so-$1.out"); [ -n "$o" ] && echo "$o" | grep -v "nodes processed" > $W/so-$1.txt; grep -q "SO1END\|NOMOUNT\|REFUSED" $W/so-$1.txt 2>/dev/null && break; done; grep -q SO1END $W/so-$1.txt || echo "$1: NO END MARKER"; cut -c1-170 $W/so-$1.txt; }
k0=$(V 'md5sum /boot/system/kernel_x86_64 | cut -c1-8'); [ "$k0" = 088ec583 ] || { echo "NOT STOCK ($k0), stop"; exit 1; }
V 'df /boot' | grep -q usb && { echo "BOOT ON USB?? stop"; exit 1; }
for f in out/kernel.m out/kernel.we out/bfs.main so1.sh trfs.c; do Vin "cat > ~/b170/$f" < $W/$f; l=$(md5sum < $W/$f | cut -c1-8); r=$(V "md5sum < ~/b170/$f | cut -c1-8"); echo "copy $f: $l $r"; [ -n "$l" ] && [ "$l" = "$r" ] || { echo "COPY FAILED, stop"; exit 1; }; done
V 'cd ~/b170 && gcc -O1 -o trfs trfs.c && echo "trfs built"; ls haiku-m.hpkg haiku-we.hpkg' | grep -q "trfs built" || { echo "TRFS BUILD FAILED, stop"; exit 1; }
V 'ls ~/b170/haiku-m.hpkg ~/b170/haiku-we.hpkg' | grep -c hpkg | grep -q 2 || { echo "PACKAGES FROM t172 MISSING, stop"; exit 1; }
T=60 V 'pkgman uninstall -y haiku_devel > /dev/null 2>&1; echo "devel left $(ls /boot/system/packages | grep -c ^haiku_devel)"'
for v in "we 1800" "m 600"; do set -- $v; echo "== $(date +%T) install $1: kernel.$1 + bfs main"; mark; T=300 V "pkgman install -y ~/b170/haiku-$1.hpkg 2>&1 | tail -1; sync; (sleep 1; shutdown -r) > /dev/null 2>&1 &"
 up || { echo "NOT BACK after $1 install: needs the user (boot menu, previous state)"; exit 1; }
 wk=$(md5sum < $W/out/kernel.$1 | cut -c1-8); wb=$(md5sum < $W/out/bfs.main | cut -c1-8)
 k=$(V "md5sum /boot/system/kernel_x86_64 | cut -c1-8"); b=$(V "md5sum /boot/system/add-ons/kernel/file_systems/bfs | cut -c1-8")
 echo "$1 loaded: kernel $k (want $wk), bfs $b (want $wb)"; [ -n "$k" ] && [ "$k" = "$wk" ] && [ "$b" = "$wb" ] || { echo "$1: WRONG BUILD, skip"; continue; }
 run $1 $2
done
echo "== $(date +%T) restore stock"; mark; T=300 V "pkgman install -y ~/perf/pkg/haiku-r1~beta6_hrev60072_3092-1-x86_64.hpkg ~/perf/pkg/haiku_devel-r1~beta6_hrev60072_3092-1-x86_64.hpkg 2>&1 | tail -1; sync; (sleep 1; shutdown -r) > /dev/null 2>&1 &"
up || { echo "NOT BACK after restore: needs the user"; exit 1; }
k=$(V 'md5sum /boot/system/kernel_x86_64 | cut -c1-8'); b=$(V 'md5sum /boot/system/add-ons/kernel/file_systems/bfs | cut -c1-8'); d=$(V 'ls /boot/system/packages | grep -c ^haiku_devel'); p=$(V 'md5sum /boot/system/packages/haiku-r1* | cut -c1-8')
echo "after restore: kernel $k, bfs $b (want 444af93b), haiku pkg $p (want f58b8282), devel $d"
[ "$k" = 088ec583 ] && [ "$b" = 444af93b ] && [ "$p" = f58b8282 ] && rel "stock 3092 restored and booted (kernel 088ec583, bfs 444af93b, haiku package f58b8282, haiku_devel $d checked); ~/b170 left (test files). t174 done (vm write error report soak)." || echo "RESTORE CHECK FAILED, laptop still booked"
echo T174END
