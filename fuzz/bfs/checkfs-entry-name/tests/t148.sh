# t148.sh (Windows side): VM 109 (x86_gcc2), checkfs entry report fix, third try. c0 = kernel_x86 main 3e87b746 + bfs main + STOCK disk-system
# add-on; c1 = kernel main + bfs fix + disk-system add-on built from c95e3026c6 (the 2732 source) + the BFSAddOn hunk. cr148.sh each, soak
# on c1. Own snapshot nvmm148-claude, rollback + delete after. (t146: bfs on the stock kernel hung; t147: add-on from main needs new libbe.)
S=$SCRATCH; W=$S/lapn/b148; C=$SCRATCH0/t15585/COORDINATION.md; SN=nvmm148-claude
P() { timeout ${T:-120} ssh -i $HOME/.ssh/proxmox_root_ed25519 -o IdentitiesOnly=yes -o ConnectTimeout=10 root@HOST "$1" < /dev/null; }
V() { timeout ${T:-30} sh $S/v109.sh "$1" < /dev/null 2>/dev/null; }
Vin() { timeout 180 sh $S/v109.sh "$1" 2>/dev/null; }
up() { sleep 60; for i in $(seq 1 60); do m=$(V 'ps | grep -c "[b]in/sleep 999998"'); case "$m" in 0) return 0;; esac; sleep 10; done; return 1; }
mark() { V "(nohup sleep 999998 > /dev/null 2>&1 &)"; echo "marker $(V 'ps | grep -c "[b]in/sleep 999998"')"; }
rel() { echo "- 2026-12-19 $(date +%H:%M) nvmm-audit (alan-be): VM 109 RELEASED: $1" >> $C; }
k0=$(V 'md5sum /boot/system/kernel_x86 | cut -c1-8'); echo "stock kernel_x86 $k0"; [ "$k0" = 5106ec28 ] || { echo "NOT THE EXPECTED STOCK ($k0), stop"; exit 1; }
k0=$(V 'md5sum /boot/system/kernel_x86 | cut -c1-8'); echo "stock kernel_x86 $k0"; [ "$k0" = 5106ec28 ] || { echo "NOT THE EXPECTED STOCK ($k0), stop"; exit 1; }
ds0=$(V 'md5sum /boot/system/add-ons/disk_systems/bfs | cut -c1-8'); echo "stock disk-system add-on $ds0"
P 'qm listsnapshot 109' | grep -v "pre-base-update-claude\|current" | grep -q '\->' && { P 'qm listsnapshot 109'; echo "OTHER SNAPSHOT PRESENT, stop"; exit 1; }
V 'mkdir -p ~/b148'; for f in kernel.main bfs.main bfs.fix cr148.sh sn146.sh symcheck.sh b148.sh ds-hunk.patch; do Vin "cat > ~/b148/$f" < $W/$f; l=$(md5sum < $W/$f | cut -c1-8); r=$(V "md5sum < ~/b148/$f | cut -c1-8"); echo "copy $f: $l $r"; [ "$l" = "$r" ] || { echo "COPY FAILED, stop"; exit 1; }; done
echo "== $(date +%T) build add-on"; V '(nohup bash ~/b148/b148.sh > ~/b148/b148.out 2>&1 &)'; for i in $(seq 1 200); do sleep 20; V 'cat ~/b148/b148.out' > $W/b148.out; grep -q "B148END\|APPLYFAILED\|BUILDFAILED\|COPYFAILED" $W/b148.out && break; done; cat $W/b148.out | cut -c1-200
grep -q B148END $W/b148.out && ! grep -q IDENTICAL $W/b148.out || { echo "BUILD NOT OK, nothing changed (no snapshot)"; exit 1; }
T=60 V 'cat ~/b148/out/ds.c95fix' > $W/ds.c95fix; T=60 V 'cat ~/b148/out/ds.c95' > $W/ds.c95; md5sum $W/ds.c95 $W/ds.c95fix | cut -c1-8
for b in bfs.main bfs.fix; do s=$(V "bash ~/b148/symcheck.sh ~/b148/$b ~/b148/kernel.main"); echo "sym $b on kernel.main: $s"; echo "$s" | grep -q SYMOK || { echo "SYMBOLS MISSING, stop before any change"; exit 1; }; done
V sync; P "qm snapshot 109 $SN --description 'nvmm-audit (alan-be) t148 checkfs entry report; delete after'"; P 'qm listsnapshot 109' | grep -q $SN || { echo "NO SNAPSHOT, stop"; exit 1; }
T=600 V 'cd ~/b148; H=$(ls /boot/system/packages/haiku-r1*2732*x86_gcc2.hpkg); for v in "c0 main 9850" "c1 fix 9851"; do set -- $v; rm -rf d; mkdir d; package extract -C d $H && [ -f d/add-ons/disk_systems/bfs ] && cp kernel.main d/kernel_x86 && cp bfs.$2 d/add-ons/kernel/file_systems/bfs && { [ $2 = main ] || cp out/ds.c95fix d/add-ons/disk_systems/bfs; } && sed -i "s/^\(version[[:space:]].*\)-[0-9]*\$/\1-$3/" d/.PackageInfo && package create -C d haiku-$1.hpkg > /dev/null 2>&1; echo "pkg $1 rc $? $(grep ^version d/.PackageInfo)"; done; rm -rf d; pkgman uninstall -y haiku_devel haiku_x86_devel > /dev/null 2>&1; echo "devel left $(ls /boot/system/packages | grep -c _devel-r1)"'
for v in "c0 main" "c1 fix"; do set -- $v; echo "== $(date +%T) install $1: kernel main, bfs $2"; mark; T=300 V "pkgman install -y ~/b148/haiku-$1.hpkg 2>&1 | tail -1; sync; (sleep 1; shutdown -r) > /dev/null 2>&1 &"
 up || { echo "NOT BACK after $1 install: rolling back"; break; }
 wd=$ds0; [ $2 = fix ] && wd=$(md5sum < $W/ds.c95fix | cut -c1-8)
 k=$(V "md5sum /boot/system/kernel_x86 | cut -c1-8"); b=$(V "md5sum /boot/system/add-ons/kernel/file_systems/bfs | cut -c1-8"); d=$(V "md5sum /boot/system/add-ons/disk_systems/bfs | cut -c1-8"); wb=$(md5sum < $W/bfs.$2 | cut -c1-8)
 echo "$1 loaded: kernel $k (want 3e87b746), bfs $b (want $wb), disk system $d (want $wd)"; [ "$k" = 3e87b746 ] && [ -n "$b" ] && [ "$b" = "$wb" ] && [ "$d" = "$wd" ] || { echo "$1: WRONG BUILD, skip"; continue; }
 T=180 V "bash ~/b148/cr148.sh" > $W/cr-$1.txt 2>&1; cat $W/cr-$1.txt | cut -c1-170; V 'df | grep -q scsi/0/0/0 && unmount /mnt/cr'
 [ $1 = c1 ] && { V "(nohup bash ~/b148/sn146.sh > ~/b148/sn.out 2>&1 &)"; for i in $(seq 1 150); do sleep 20; o=$(T=40 V "cat ~/b148/sn.out"); [ -n "$o" ] && echo "$o" > $W/sn-c1.txt; grep -q "SNEND\|REFUSED\|NOMOUNT" $W/sn-c1.txt 2>/dev/null && break; done; grep -q SNEND $W/sn-c1.txt || echo "NO END MARKER"; cat $W/sn-c1.txt | cut -c1-170; }
 V "grep -c 'PANIC\|vm_page_fault\|kernel_debugger' /var/log/syslog" | sed "s/^/$1 syslog panic lines: /" || echo "$1: VM NOT ANSWERING"; done
echo "== $(date +%T) rollback"; T=300 P "qm rollback 109 $SN 2>&1 | tail -1; qm status 109; qm start 109 2>&1 | tail -1; sleep 5; qm delsnapshot 109 $SN 2>&1 | tail -1; qm listsnapshot 109"
sleep 90; for i in $(seq 1 30); do k=$(V 'md5sum /boot/system/kernel_x86 | cut -c1-8'); [ -n "$k" ] && break; sleep 10; done
b=$(V 'md5sum /boot/system/add-ons/kernel/file_systems/bfs | cut -c1-8'); d=$(V 'ls /boot/system/packages | grep -c _devel-r1'); s=$(P 'qm listsnapshot 109' | grep -c $SN); a=$(P 'qm config 109 | grep -c ^args')
echo "after rollback: kernel $k (want 5106ec28), bfs $b (want aa58bc87), devel $d, my snapshot left $s, args lines $a"
[ "$k" = 5106ec28 ] && [ "$b" = aa58bc87 ] && [ "$s" = 0 ] && [ "$a" = 0 ] && rel "rolled back to stock 2732 (kernel_x86 5106ec28, bfs aa58bc87, devel packages $d), my snapshot $SN deleted, pre-base-update-claude kept." || echo "ROLLBACK CHECK FAILED, VM 109 still booked"
echo T148END
