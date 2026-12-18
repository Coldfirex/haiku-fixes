# t132.sh (Windows side): laptop, image-io fix kernel e039fc43 (+ bfs 1685edac): trunc132 40 rounds, then img132; stock restored after.
S=/c/Users/Alan/AppData/Local/Temp/claude/s/075058039172/scratchpad; W=$S/lapn/b132
C=/c/Users/Alan/AppData/Local/Temp/claude/ca7dd5780012f1f0/6fd6e46e-2c50-4c23-87e4-b7a3508b9f30/scratchpad/t15585/COORDINATION.md
V() { timeout ${T:-30} sh $S/lap.sh "$1" < /dev/null 2>/dev/null; }
Vin() { timeout 120 sh $S/lap.sh "$1" 2>/dev/null; }
up() { sleep 90; for i in $(seq 1 80); do m=$(V 'ps | grep -c "[b]in/sleep 999998"'); case "$m" in 0) return 0;; esac; sleep 10; done; return 1; }
mark() { V "(nohup sleep 999998 > /dev/null 2>&1 &)"; echo "marker $(V 'ps | grep -c "[b]in/sleep 999998"')"; }
rel() { echo "- 2026-12-18 $(date +%H:%M) nvmm-audit (alan-be): LAPTOP RELEASED: $1" >> $C; }
k0=$(V 'md5sum /boot/system/kernel_x86_64 | cut -c1-8'); [ "$k0" = d4292f36 ] || { echo "NOT STOCK ($k0), stop"; rel "nothing changed (not stock at start)"; exit 1; }
V 'df | grep -q usb/0/0 && echo MOUNTED' | grep -q MOUNTED && { echo "USB MOUNTED, stop"; rel "nothing changed"; exit 1; }
V 'mkdir -p ~/b132/out'
for f in out/kernel.fix out/bfs.fix trunc132.sh img132.sh imgtest.sh frag.c shrinkstress.c; do Vin "cat > ~/b132/$f" < $W/$f; l=$(md5sum < $W/$f | cut -c1-8); r=$(V "md5sum < ~/b132/$f | cut -c1-8"); echo "copy $f: $l $r"; [ "$l" = "$r" ] || { echo "COPY FAILED, stop"; rel "nothing changed (copy failed)"; exit 1; }; done
T=300 V 'cd ~/b132 && gcc -O2 -o frag frag.c && gcc -O2 -o shrinkstress shrinkstress.c && echo "tools ok"; cp /boot/system/packages/haiku_devel-r1~beta6_hrev60072_2732-1-x86_64.hpkg ~/b132/ && echo "devel saved"'
T=900 V 'cd ~/b132 && p=~/perf/pkg/haiku-r1~beta6_hrev60072_2732-1-x86_64.hpkg && rm -rf d && mkdir d && package extract -C d $p && cp out/kernel.fix d/kernel_x86_64 && cp out/bfs.fix d/add-ons/kernel/file_systems/bfs && sed -i "s/^\(version[[:space:]].*\)-[0-9]*\$/\1-9813/" d/.PackageInfo && package create -C d haiku-fix.hpkg > /dev/null 2>&1; echo "pkg rc $? $(grep ^version d/.PackageInfo)"; rm -rf d; pkgman uninstall -y haiku_devel > /dev/null 2>&1; echo "devel left $(ls /boot/system/packages | grep -c ^haiku_devel)"'
echo "== $(date +%T) install fix"; mark; T=300 V "pkgman install -y ~/b132/haiku-fix.hpkg 2>&1 | tail -1; sync; (sleep 1; shutdown -r) > /dev/null 2>&1 &"
up || { echo "NOT BACK after install, stop: needs the user"; exit 1; }
k=$(V 'md5sum /boot/system/kernel_x86_64 | cut -c1-8'); b=$(V 'md5sum /boot/system/add-ons/kernel/file_systems/bfs | cut -c1-8'); echo "fix: kernel $k (want e039fc43), bfs $b (want 1685edac)"
ok=1; [ "$k" = e039fc43 ] && [ "$b" = 1685edac ] || { echo "WRONG BUILD LOADED, skipping tests"; ok=0; }
run() { V "(nohup bash ~/b132/$1 $2 > ~/b132/$1.out 2>&1 &)"; last=""; still=0
 while :; do sleep 60; o=$(T=40 V "cat ~/b132/$1.out"); [ -n "$o" ] && echo "$o" > $W/$1.txt
  grep -q "$3\|REFUSED" $W/$1.txt 2>/dev/null && return 0
  n=$(wc -l < $W/$1.txt 2>/dev/null); if [ "$n" = "$last" ]; then still=$((still+1)); else still=0; last=$n; fi
  [ $still -ge 15 ] && { echo "$1: HANG? no new line for 15 min ($(date +%T)); answers ssh: $(V 'echo yes')"; return 1; }; done; }
if [ $ok = 1 ]; then echo "== $(date +%T) trunc"; run trunc132.sh 40 TRUNCEND; grep -v "nodes processed" $W/trunc132.sh.txt | tail -50
 echo "== $(date +%T) img"; run img132.sh "" IMG132END; grep -v "nodes processed" $W/img132.sh.txt | tail -60; fi
echo "== $(date +%T) restore stock"; mark; T=300 V "pkgman install -y ~/perf/pkg/haiku-r1~beta6_hrev60072_2732-1-x86_64.hpkg ~/b132/haiku_devel-r1~beta6_hrev60072_2732-1-x86_64.hpkg 2>&1 | tail -1; sync; (sleep 1; shutdown -r) > /dev/null 2>&1 &"
up || { echo "NOT BACK after restore: needs the user"; exit 1; }
k=$(V 'md5sum /boot/system/kernel_x86_64 | cut -c1-8'); b=$(V 'md5sum /boot/system/add-ons/kernel/file_systems/bfs | cut -c1-8'); d=$(V 'ls /boot/system/packages | grep -c ^haiku_devel'); p=$(V 'md5sum /boot/system/packages/haiku-r1* | cut -c1-8')
echo "after restore: kernel $k (want d4292f36), bfs $b, haiku pkg $p (want 024ecd19), devel $d"
[ "$k" = d4292f36 ] && [ "$p" = 024ecd19 ] && rel "stock 2732 restored and booted (kernel d4292f36, haiku package 024ecd19, haiku_devel $d checked); USB disk reformatted by the test (pwsoak volume gone, as allowed); ~/b132 left. Result in hf fuzz/bfs/image-io-deadlock/README.md." || echo "RESTORE CHECK FAILED, laptop still booked"
echo T132END
