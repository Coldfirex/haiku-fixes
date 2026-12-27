#!/bin/bash
# isn-remote.sh: iso9660 and ntfs under load while memory is short. Contents are always compared; calls that fail without memory are counted apart.
W=~/isn; L=$W/isn.log; M=/isnm; exec > $L 2>&1; bad=0; cd $W; rm -f w.ref w.err r.*
F() { echo "FAIL $*"; bad=$((bad+1)); }; P() { echo "PASS $*"; }; end() { echo "ISN-END bad $bad"; exit; }
um() { local k; for k in $(seq 1 60); do unmount $M 2>/dev/null && return 0; sleep 1; done; F "$1: unmount"; end; }
boot() { cat /var/log/syslog.old /var/log/syslog 2>/dev/null | awk '/Welcome to kernel debugger output/{n=0} {a[n++]=$0} END{for(i=0;i<n;i++)print a[i]}'; }
low() { boot | grep -aEc "low resource (pages|memory):"; }
[ -x $W/memhog ] || gcc -D_DEFAULT_SOURCE -O1 -o $W/memhog $W/memhog.c || { F memhog; end; }; mkdir -p $M src; echo "kernel $(md5sum < /boot/system/kernel_x86_64 | cut -c1-8)"
for d in $(seq 1 30); do mkdir -p src/d$d; for f in $(seq 1 60); do echo "file $f in $d" > src/d$d/f$f.txt; done; done; for f in 1 2 3 4 5 6; do head -c 25000000 /dev/urandom > src/big$f; done
(cd src && find . -type f -print0 | sort -z | xargs -0 md5sum) > sums; echo "files $(wc -l < sums)"
command -v mkisofs > /dev/null || pkgman install -y cdrtools < /dev/null > /dev/null 2>&1; mkisofs -quiet -R -V ISN -o iso.img src; [ -s iso.img ] || { F "iso image"; end; }
dd if=/dev/zero of=ntfs.img bs=1M count=500 2>/dev/null; N=$(diskimage register $W/ntfs.img 2>&1 | grep -oE '/dev/[^ "]*' | tail -1); [ -e "$N" ] || { F "no file device ($N)"; end; }
for k in 1 2 3 4 5; do mkfs -q -t ntfs $N isn < /dev/null && break; echo "mkfs ntfs try $k failed"; sleep 5; done; [ $k = 5 ] && { F "mkfs ntfs"; end; }; mount -t ntfs $N $M || { F "mount ntfs"; end; }; cp -r src/. $M/; sync; um copy
chk() { (cd $M && md5sum -c --quiet $W/sums 2>/dev/null) > $1; }	# prints only files that differ or could not be read
[ -n "$DRY" ] || { t0=$SECONDS; echo "first use of all memory: $(~/isn/memhog 24 420), $((SECONDS-t0)) s"; echo "again: $(~/isn/memhog 3 40)"; }
for fs in iso9660 ntfs; do for r in ${ROUNDS:-1 2 3 4 5 6}; do if [ $fs = ntfs ]; then mount -t ntfs $N $M; else mount -t iso9660 -ro $W/iso.img $M; fi || { F "$fs $r mount"; break; }
	b=$(low); ./memhog ${FREE:-3} 45 > hog.out 2>&1 & v=$!; sleep 6; rm -f r.*; p=""; e=$((SECONDS+38))
	for t in 1 2 3; do (k=0; while [ $SECONDS -lt $e ]; do k=$((k+1)); chk r.$t.$k; done; echo $k > n.$t) & p="$p $!"; done
	(k=0; while [ $SECONDS -lt $e ]; do find $M | wc -l > /dev/null; ls -lR $M > /dev/null 2>&1; k=$((k+1)); done) & p="$p $!"
	: > w.err; if [ $fs = ntfs ]; then (k=0; while [ $SECONDS -lt $e ]; do k=$((k+1)); x=$M/w$r-$((k%40)); if head -c $((k*7%90000+1)) src/big1 > w.src && cp w.src $x 2>/dev/null; then cmp -s w.src $x || { cat $x > /dev/null 2>&1 && ! cmp -s w.src $x && echo "$x differs" >> w.err; }; else echo refused >> w.ref; fi; [ $((k%3)) = 0 ] && rm -f $x; done; echo $k > n.w) & p="$p $!"; fi
	wait $p; wait $v; w=$(cat r.*.* 2>/dev/null | grep -c 'FAILED$'); o=$(cat r.*.* 2>/dev/null | grep -c 'FAILED open or read'); x="$(cat n.1 n.2 n.3 | tr '\n' ' ')passes, $(sed -n 's/^memhog: //p' hog.out), low lines $(( $(low) - b )), not readable for now $o"
	[ $fs = ntfs ] && x="$x, writes $(cat n.w)"; [ $w = 0 ] && [ ! -s w.err ] && P "$fs $r: $x" || F "$fs $r: $w wrong, $(wc -l < w.err) wrong writes; $x"
	chk after; [ -s after ] && { F "$fs $r: with memory again: $(wc -l < after) files"; head -3 after; } || P "$fs $r: all files right with memory again"; rm -f $M/w$r-* 2>/dev/null; um "$fs $r"; done; done
echo "refused writes $(cat w.ref 2>/dev/null | wc -l)"; echo "panics $(boot | grep -ciE 'PANIC|ASSERT F')"; boot | grep -aiE 'iso9660|ntfs' | sort | uniq -c | sort -rn | head -8 | cut -c1-160; end
