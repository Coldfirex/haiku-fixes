#!/bin/bash
# exshow.sh <variant>...: Expander "Show contents" of the 20,000-file zip (made by exout.sh in ~/extest/eo).
# (1) listing: time until the archiver exits, and the slowest answer of the window to a scripting request
# (hey, every 0.5 s) meanwhile; then the window must still answer. (2) hide the contents 1 s into a listing
# (StopListing): the archiver must be gone within 3 s and the window must answer.
A=~/extest; X=$A/eo
killapp() { for t in $(ps | awk -v n="$1" 'index($1, n) { for (i = 2; i <= NF; i++) if ($i ~ /^[0-9]+$/) { print $i; break } }'); do kill -9 $t; done; sleep 1; }
lister() { ps | grep -c -E "^(/[^ ]*/)?(unzip|zipinfo)[ ]" ; }
ms() { echo $(( $(date +%s%N) / 1000000 )); }
[ -f $X/big.zip ] || { echo "no big.zip"; exit 1; }
for v in "$@"; do
	B=$A/$v/Expander; echo "######## $v"
	for r in 1 2; do
		killapp Expander; killapp unzip
		$B $X/big.zip $X/u >/dev/null 2>&1 & sleep 3
		s=$(ms); timeout 5 hey Expander 'mSHO' of Window 0 > /dev/null; worst=0; probes=0; fails=0; seen=0
		while true; do
			t0=$(ms); if timeout 10 hey Expander get Title of Window 0 > /dev/null 2>&1; then :; else fails=$((fails+1)); fi; d=$(( $(ms) - t0 ))
			probes=$((probes+1)); [ $d -gt $worst ] && worst=$d
			n=$(lister); [ $n -gt 0 ] && seen=1
			[ $seen = 1 ] && [ $n = 0 ] && break
			[ $(( $(ms) - s )) -gt 240000 ] && { echo "  gave up after 240 s"; break; }
			sleep 0.5
		done
		e=$(ms)
		t0=$(ms); timeout 10 hey Expander get Title of Window 0 > /dev/null 2>&1; after=$(( $(ms) - t0 ))
		echo "  listing run $r: archiver ran ~$(( e - s )) ms; $probes probes, slowest answer $worst ms, $fails failed; answer after the listing: $after ms"
	done
	killapp Expander; killapp unzip
	$B $X/big.zip $X/u >/dev/null 2>&1 & sleep 3
	timeout 5 hey Expander 'mSHO' of Window 0 > /dev/null; sleep 1
	before=$(lister); t0=$(ms); timeout 10 hey Expander 'mSHO' of Window 0 > /dev/null; hide=$(( $(ms) - t0 ))
	gone=no; for i in $(seq 1 15); do [ $(lister) = 0 ] && { gone="after $((i*200)) ms"; break; }; sleep 0.2; done
	t0=$(ms); timeout 10 hey Expander get Title of Window 0 > /dev/null 2>&1 && ok=yes || ok=NO; ans=$(( $(ms) - t0 ))
	echo "  hide 1 s into the listing: archiver running before: $before; hide request took $hide ms; archiver gone: $gone; window answers: $ok ($ans ms)"
	killapp Expander; killapp unzip
done
echo "== done"
