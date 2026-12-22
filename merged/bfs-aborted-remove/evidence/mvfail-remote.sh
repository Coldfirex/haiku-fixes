# mvfail-remote.sh <device>: failed cross-directory moves of a directory on a scratch BFS disk (test-only hook: every
# other move of a directory to a name with "failmv" fails in transaction.Done()). After a failed move, "dir/.." must
# still be the old parent; after the move that works, the new one.
D=$1; M=/mvfail; bad=0; ok() { echo "ok   $1"; }; no() { echo "BAD  $1"; bad=$((bad+1)); }
case $(df /boot | grep -o '/dev/disk[^ ]*') in $D|${D%raw}*) echo "that is the boot disk"; exit 1;; esac
mp() { df | sed "s/\x1b\[[0-9;]*m//g" | awk -v d=$D '$NF==d {print p} {p=$1}' | head -1; }
m=$(mp); [ -n "$m" ] && { echo "unmounting $m"; unmount "$m" || { echo "scratch busy at $m, stopping"; exit 1; }; }
# ren: one rename() call (mv can fall back to copy + remove when rename() fails, which hides the failure).
RN=$(dirname $0)/ren; [ -x $RN ] || { echo "no $RN (build ren.c before installing the test package)"; exit 1; }
mkdir -p $M; mkfs -t bfs -q $D mvfail > /dev/null 2>&1 || { echo "mkfs failed"; exit 1; }; mount -t bfs $D $M || exit 1; cd $M
# Round 0, traced: the first failmv move is the injected one (every other move fails); show what rename() returned.
mkdir -p a b a/d0; strace mv a/d0 b/d0-failmv > /var/shared_memory/mv-strace.txt 2>&1; echo "round 0: mv under strace: $(grep -aE "rename|_kern_rename" /var/shared_memory/mv-strace.txt | tail -3 | tr "\n" " ")"; echo "round 0: in a: $(ls a | tr "\n" " "), in b: $(ls b | tr "\n" " ")"; [ -d a/d0 ] && mv a/d0 b/d0-failmv; rm -rf a/d0 b/d0-failmv
for r in $(seq 1 20); do
	mkdir -p a b; mkdir a/d$r; echo "data $r" > a/d$r/inside; ls a/d$r/.. > /dev/null
	[ $r -gt 10 ] && sync
	# every other failmv move fails: if this one was let through (mv in round 0 may have used one turn), move it back
	# (that name has no "failmv", so it is not counted) and try again.
	f=0; if e=$($RN a/d$r b/d$r-failmv 2>&1); then echo "     round $r: turn let through, moved back"; $RN b/d$r-failmv a/d$r || no "round $r: move back failed"
		e=$($RN a/d$r b/d$r-failmv 2>&1) || f=1; else f=1; fi
	if [ $f = 0 ]; then no "round $r: first move did not fail"; else echo "     round $r: rename said: $e"
		[ -d a/d$r ] && [ ! -e b/d$r-failmv ] || no "round $r: not in a after the failed move"
		ls a/d$r/.. | grep -qx "d$r" && ok "round $r: a/d$r/.. is a" || no "round $r: a/d$r/.. lists: $(ls a/d$r/.. | tr '\n' ' ')"
		( cd a/d$r && cd -P .. && ls | grep -qx "d$r" ) || no "round $r: cd -P .. from a/d$r is not a"; fi
	$RN a/d$r b/d$r-failmv || no "round $r: second move failed"
	ls b/d$r-failmv/.. | grep -qx "d$r-failmv" && [ "$(cat b/d$r-failmv/inside)" = "data $r" ] && ok "round $r: moved, b/d$r-failmv/.. is b" || no "round $r: after the move: $(ls b/d$r-failmv/.. | tr '\n' ' ')"
	rm -rf b/d$r-failmv
done
cd /; if unmount $M; then echo unmounted; mount -t bfs $D $M; else no "unmount: busy (a reference left behind?)"; fi; checkfs -c $M > /var/shared_memory/mv.txt 2>&1; echo "checkfs exit $?"; tr '\r' '\n' < /var/shared_memory/mv.txt | grep -vE '^ *$|nodes processed'; unmount $M
echo "injected failures: $(cat /var/log/syslog 2>/dev/null | grep -c 'TESTFAIL move')"; echo "MVFAIL-END bad $bad"
