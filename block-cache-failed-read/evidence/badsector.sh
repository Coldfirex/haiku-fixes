# badsector.sh <device>: made by prepimg.sh, the error added afterwards; the disk returns an error for every read of one sector, which belongs to a directory's B+tree. Lookups that need it must fail, everything else must work, and the volume must unmount.
D=$1; M=/mnt/bs; bad=0; case $(df /boot | grep -o '/dev/disk[^ ]*') in $D|${D%raw}*) echo "that is the boot disk"; exit 1;; esac; df | grep -q "${D%raw}" && { echo "is mounted"; exit 1; }
um() { (unmount $M > ~/bsum 2>&1; echo $? > ~/bsdone) > /dev/null 2>&1 < /dev/null & for k in $(seq 1 30); do sleep 1; [ -e ~/bsdone ] && { r=$(cat ~/bsdone); rm -f ~/bsdone; [ "$r" = 0 ] && return 0; (unmount $M > ~/bsum 2>&1; echo $? > ~/bsdone) > /dev/null 2>&1 < /dev/null & }; done; return 1; }
mkdir -p $M ~/bs; rm -f ~/bs/* ~/bsdone; mount -t bfs $D $M || { echo "no disk"; exit 1; }; df $M | grep -i "total blocks"; um || { echo "first unmount failed"; exit 1; }
for r in 1 2 3; do mount -t bfs $D $M || { echo "round $r: no mount"; exit 1; }; S=$(grep -c "could not read block" /var/log/syslog)
	for i in 0 1 2 3 4 5 6 7; do (ls -d $M/d/a-name-of-some-length-01500$i > ~/bs/out$r.$i 2>&1; echo "exit $?" > ~/bs/done$r.$i) > /dev/null 2>&1 < /dev/null & done
	for k in $(seq 1 60); do [ $(ls ~/bs/done$r.* 2> /dev/null | wc -l) = 8 ] && break; sleep 1; done; n=$(ls ~/bs/done$r.* 2> /dev/null | wc -l); e=$(cat ~/bs/done$r.* 2> /dev/null | grep -vc 'exit 0')
	g=0; for j in 000001 004000 008000 019999; do ls -d $M/d/a-name-of-some-length-$j > /dev/null 2>&1 && g=$((g+1)); done
	echo "round $r: $n of 8 lookups came back after $k s, $e with an error; other names found: $g of 4; blocks: $(grep "could not read block" /var/log/syslog | tail -n +$((S+1)) | sed 's/.*read block \([0-9]*\).*error: /\1 /' | sort | uniq -c | tr '\n' ';')"
	[ $n = 8 ] && [ $e -ge 1 ] && [ $g = 4 ] || bad=$((bad+1)); if um; then echo "round $r: unmounted"; else echo "round $r: not unmounted within 30 s: $(cat ~/bsum)"; bad=$((bad+1)); echo "BADSECTOR-END bad $bad"; exit 0; fi; done
grep -iE "nvme|libnvme" /var/log/syslog | grep -iE "error|fail|status" | tail -n 3; echo "BADSECTOR-END bad $bad"
