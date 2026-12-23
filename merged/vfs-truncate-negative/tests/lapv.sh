# lapv.sh (Windows side): laptop, real hardware, VFS negative-ftruncate fix. Recipe from alan-be's t150.sh.
# v0 = kernel main 76688df9fd (c75306ef) + bfs/fat main; v1 = kernel main + fix (b9b9173e) + same bfs/fat. lv.sh each
# (soak on v1); stock 3092 restored and checked after. Package suffixes -9871 / -9872.
S=<scratch>; W=$S/lapv; C=<scratch>
export SSH_ASKPASS=$S/askpass.sh SSH_ASKPASS_REQUIRE=force DISPLAY=:0
V() { timeout ${T:-30} ssh -o LogLevel=ERROR -o ConnectTimeout=10 user@<laptop> "$1" < /dev/null 2>/dev/null; }
Vin() { timeout 120 ssh -o LogLevel=ERROR -o ConnectTimeout=10 user@<laptop> "$1" 2>/dev/null; }
up() { sleep 90; for i in $(seq 1 80); do m=$(V 'ps | grep -c "[b]in/sleep 999998"'); case "$m" in 0) return 0;; esac; sleep 10; done; return 1; }
mark() { V "(nohup sleep 999998 > /dev/null 2>&1 &)"; echo "marker $(V 'ps | grep -c "[b]in/sleep 999998"')"; }
k0=$(V 'md5sum /boot/system/kernel_x86_64 | cut -c1-8'); [ "$k0" = 088ec583 ] || { echo "NOT STOCK ($k0), stop"; exit 1; }
V 'df /boot' | grep -q usb && { echo "BOOT ON USB?? stop"; exit 1; }
f0=$(V 'md5sum /boot/system/add-ons/kernel/file_systems/fat | cut -c1-8'); echo "stock fat $f0"
V 'mkdir -p ~/pvl/out'; for f in out/kernel-main out/kernel-fix out/bfs-main out/fat-main symcheck.sh; do Vin "cat > ~/pvl/$f" < $W/$f; l=$(md5sum < $W/$f | cut -c1-8); r=$(V "md5sum < ~/pvl/$f | cut -c1-8"); echo "copy $f: $l $r"; [ "$l" = "$r" ] || { echo "COPY FAILED, stop"; exit 1; }; done
for k in main fix; do for a in bfs fat; do s=$(V "bash ~/pvl/symcheck.sh ~/pvl/out/$a-main ~/pvl/out/kernel-$k"); echo "sym $a vs kernel-$k: $s"; echo "$s" | grep -q SYMOK || { echo "SYMBOLS MISSING, stop before any install"; exit 1; }; done; done
T=900 V 'cd ~/pvl && for v in "main 9871 v0" "fix 9872 v1"; do set -- $v; rm -rf d; mkdir d; package extract -C d ~/perf/pkg/haiku-r1~beta6_hrev60072_3092-1-x86_64.hpkg && [ -f d/add-ons/kernel/file_systems/fat ] && cp out/kernel-$1 d/kernel_x86_64 && cp out/bfs-main d/add-ons/kernel/file_systems/bfs && cp out/fat-main d/add-ons/kernel/file_systems/fat && sed -i "s/^\(version[[:space:]].*\)-[0-9]*\$/\1-$2/" d/.PackageInfo; package create -C d haiku-$3.hpkg > /dev/null 2>&1; echo "pkg $3 rc $? $(grep ^version d/.PackageInfo)"; done; rm -rf d; pkgman uninstall -y haiku_devel > /dev/null 2>&1; echo "devel left $(ls /boot/system/packages | grep -c ^haiku_devel)"'
for v in "main v0" "fix v1"; do set -- $v; echo "== $(date +%T) install $2: kernel $1 + bfs/fat main"; mark; T=300 V "pkgman install -y ~/pvl/haiku-$2.hpkg 2>&1 | tail -1; sync; (sleep 1; shutdown -r) > /dev/null 2>&1 &"
 up || { echo "NOT BACK after $2 install: needs the user (boot menu, previous state)"; exit 1; }
 wk=$(md5sum < $W/out/kernel-$1 | cut -c1-8); wb=$(md5sum < $W/out/bfs-main | cut -c1-8); wf=$(md5sum < $W/out/fat-main | cut -c1-8)
 k=$(V "md5sum /boot/system/kernel_x86_64 | cut -c1-8"); b=$(V "md5sum /boot/system/add-ons/kernel/file_systems/bfs | cut -c1-8"); f=$(V "md5sum /boot/system/add-ons/kernel/file_systems/fat | cut -c1-8")
 echo "$2 loaded: kernel $k (want $wk), bfs $b (want $wb), fat $f (want $wf)"; [ "$k" = "$wk" ] && [ "$b" = "$wb" ] && [ "$f" = "$wf" ] || { echo "$2: WRONG BUILD, skip"; continue; }
 sk=; [ $1 = fix ] && sk=soak; T=1500 V "bash ~/pvl/lv.sh $2 $sk" > $W/lv-$2.txt 2>&1; cat $W/lv-$2.txt | cut -c1-170
done
echo "== $(date +%T) restore stock"; mark; T=300 V "pkgman install -y ~/perf/pkg/haiku-r1~beta6_hrev60072_3092-1-x86_64.hpkg ~/perf/pkg/haiku_devel-r1~beta6_hrev60072_3092-1-x86_64.hpkg 2>&1 | tail -1; sync; (sleep 1; shutdown -r) > /dev/null 2>&1 &"
up || { echo "NOT BACK after restore: needs the user"; exit 1; }
k=$(V 'md5sum /boot/system/kernel_x86_64 | cut -c1-8'); b=$(V 'md5sum /boot/system/add-ons/kernel/file_systems/bfs | cut -c1-8'); f=$(V 'md5sum /boot/system/add-ons/kernel/file_systems/fat | cut -c1-8'); d=$(V 'ls /boot/system/packages | grep -c ^haiku_devel'); p=$(V 'md5sum /boot/system/packages/haiku-r1* | cut -c1-8')
echo "after restore: kernel $k, bfs $b (want 444af93b), fat $f (want $f0), haiku pkg $p (want f58b8282), devel $d"
[ "$k" = 088ec583 ] && [ "$b" = 444af93b ] && [ "$f" = "$f0" ] && [ "$p" = f58b8282 ] && { V 'rm -rf ~/pvl'; echo "- $(date '+%Y-%m-%d %H:%M') perf-scaling (4b00da): LAPTOP RELEASED: stock 3092 restored and booted (kernel 088ec583, bfs 444af93b, fat $f0, haiku package f58b8282, haiku_devel $d checked); ~/pvl removed." >> $C; } || echo "RESTORE CHECK FAILED, laptop still booked"
echo LAPV-END
