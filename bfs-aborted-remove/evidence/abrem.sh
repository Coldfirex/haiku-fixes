# abrem-remote.sh <device> <part>: aborted BFS deletes on a scratch disk; part "one" = only one unlink (shows the bug), "all" = every case
D=$1; M=/abrem; bad=0; ok() { echo "ok   $1"; }; no() { echo "BAD  $1"; bad=$((bad+1)); }
case $(df /boot | grep -o '/dev/disk[^ ]*') in $D|${D%raw}*) echo "that is the boot disk"; exit 1;; esac
mkdir -p $M; mkfs -t bfs -q $D abrem > /dev/null 2>&1 || { echo "mkfs failed"; exit 1; }; mount -t bfs $D $M || exit 1; cd $M
used() { sync; df $M | awk '/Used Blocks/{print} ' ; }
q() { query -v $M "name==$1" | grep -c .; }
del() { # cmd path what: the first try must fail and leave everything, the second must work
	local c=$1 p=$2 w=$3 s; s=$(ls -di $p | awk '{print $1}')
	$c $p 2> /dev/null && no "$w: first delete did not fail"; [ "$(ls -di $p 2>/dev/null | awk '{print $1}')" = "$s" ] || no "$w: gone after a failed delete"
	[ -d $p ] && { [ "$(cd $p/.. && pwd -P)" = "$(cd $p && cd .. && /bin/pwd)" ] && ls $p/.. | grep -q "^$(basename $p)$" || no "$w: .. is wrong"; } || [ "$(cat $p)" = "data $p" ] || no "$w: content"
	[ $(q $(basename $p)) = 1 ] || no "$w: query does not find it"; [ ! -d $p ] && { echo "data $p" > $p || no "$w: cannot write"; }
	$c $p || no "$w: second delete failed"; [ -e $p ] && no "$w: still there"; [ $(q $(basename $p)) = 0 ] || no "$w: query still finds it"; ok "$w"; }
if [ "$2" = one ]; then echo "data x-failtx" > x-failtx; sync; rm x-failtx; echo "rm exit $?"; ls -la $M; sleep 5; echo "ONE-END still alive"; exit; fi
U0=$(used); for r in 1 2 3; do for k in failwb failtx failrr; do mkdir -p sub; echo "data sub/f-$k" > sub/f-$k; addattr -t string big "$(head -c 3000 /dev/zero | tr '\0' x)" sub/f-$k; [ $r = 2 ] && sync; del rm sub/f-$k "unlink $k $r"
	mkdir sub/d-$k; [ $r = 2 ] && sync; del rmdir sub/d-$k "rmdir $k $r"
	echo "data a" > sub/a; echo "data sub/t-$k" > sub/t-$k; mv -f sub/a sub/t-$k 2> /dev/null && no "rename $k: did not fail"; [ "$(cat sub/a)" = "data a" ] && [ "$(cat sub/t-$k)" = "data sub/t-$k" ] && [ $(q a) = 1 ] && [ $(q t-$k) = 1 ] || no "rename $k: after the failure"
	mv -f sub/a sub/t-$k && [ "$(cat sub/t-$k)" = "data a" ] && [ ! -e sub/a ] && [ $(q a) = 0 ] && [ $(q t-$k) = 1 ] && ok "rename $k $r" || no "rename $k: second try"; rm sub/t-$k; [ -e sub/t-$k ] && rm sub/t-$k
	echo "data sub/o-$k" > sub/o-$k; exec 3< sub/o-$k; rm sub/o-$k 2> /dev/null && no "open $k: did not fail"; exec 3<&-; [ "$(cat sub/o-$k)" = "data sub/o-$k" ] && ok "open file $k $r" || no "open $k"; rm sub/o-$k || no "open $k: second"
	echo "data sub/p-$k" > sub/p-$k; (exec 4< sub/p-$k; touch /tmp/ab-open; while [ -e /tmp/ab-open ]; do sleep 0.2; done; cat <&4 > /tmp/ab-read) & while [ ! -e /tmp/ab-open ]; do sleep 0.1; done
	rm sub/p-$k 2> /dev/null && no "held open $k: did not fail"; rm sub/p-$k && [ ! -e sub/p-$k ] || no "held open $k: second delete"; rm -f /tmp/ab-open; wait; [ "$(cat /tmp/ab-read)" = "data sub/p-$k" ] && ok "deleted while another process holds it open $k $r" || no "held open $k: content"
	echo "data" > sub/at; addattr -t string at-$k "$(head -c 3000 /dev/zero | tr '\0' y)" sub/at; rmattr at-$k sub/at > /dev/null 2>&1; n=$(catattr -d at-$k sub/at 2>/dev/null | wc -c); [ $n -ge 3000 ] && ok "attribute $k $r" || no "attribute $k: $n bytes left"; rmattr at-$k sub/at > /dev/null 2>&1; listattr sub/at | grep -q "at-$k" && no "attribute $k: still there"; addattr -t string again z sub/at || no "attribute $k: cannot add"; rm sub/at
	echo data > sub/au; addattr -t string au-$k "$(head -c 3000 /dev/zero | tr "\\0" y)" sub/au; addattr -t string au-$k small sub/au > /dev/null 2>&1; listattr sub/au 2> /dev/null | grep -q "au-$k" && ok "small over large attribute $k $r" || no "small over large attribute $k: gone"; rm sub/au; done; done
echo "concurrent $(date +%T)"; E=$(($(date +%s)+120)); for w in 1 2 3 4 5 6 7 8; do ( n=0; while [ $(date +%s) -lt $E ]; do k=failwb; [ $((n%3)) = 0 ] && k=failtx; [ $((n%3)) = 1 ] && k=failrr; mkdir -p c$w; echo $n > c$w/f-$k; echo $n > c$w/b; mkdir c$w/d-$k 2> /dev/null; t=0; while [ -e c$w/f-$k ]; do rm -f c$w/f-$k 2> /dev/null; t=$((t+1)); [ $t -gt 200 ] && { echo "BAD  worker $w stuck"; break; }; done; while [ -d c$w/d-$k ]; do rmdir c$w/d-$k 2> /dev/null; done; mv -f c$w/b c$w/b-$k 2> /dev/null; n=$((n+1)); done; echo "worker $w: $n rounds" ) & done
while [ $(date +%s) -lt $E ]; do ls -lR $M > /dev/null 2>&1; done; wait; for i in $(seq 1 60); do [ -z "$(ls -A $M | grep -v "^trash$")" ] && break; rm -rf c? sub 2> /dev/null; done; ls -A $M; sleep 3; U1=$(used); echo "before:$U0"; echo "after: $U1"
cd /; unmount $M && echo "unmounted" || no unmount; mount -t bfs $D $M && checkfs -c $M > /var/shared_memory/ab.txt 2>&1; echo "checkfs exit $?"; tr '\r' '\n' < /var/shared_memory/ab.txt | grep -vE '^ *$|nodes processed'; unmount $M; echo "injected failures: $(cat /var/log/syslog.old /var/log/syslog 2>/dev/null | grep -c TESTFAIL)"; echo "ALL-END bad $bad"
