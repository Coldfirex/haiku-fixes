#!/bin/bash
# exshow2.sh <variant>...: "Show contents" of big.zip, one run per variant:
# lister exit time, window caught up (first answer < 100 ms after the lister exited), slowest answer
A=~/extest; X=$A/eo
killapp() { for t in $(ps | awk -v n="$1" 'index($1, n) { for (i = 2; i <= NF; i++) if ($i ~ /^[0-9]+$/) { print $i; break } }'); do kill -9 $t; done; sleep 1; for t in $(ps | awk "/[e]xtest\/eo/ {for (i = 2; i <= NF; i++) if (\$i ~ /^[0-9]+$/) { print \$i; break }}"); do kill -9 $t; done; }
ms() { echo $(( ($(date +%s%N)-$1)/1000000 )); }
for v in "$@"; do
	B=$A/$v/Expander; killapp Expander
	$B $X/big.zip >/dev/null 2>&1 & sleep 2
	s=$(date +%s%N); timeout 5 hey Expander 'mSHO' of Window 0 >/dev/null
	lister=-1; worst=0; caught=-1
	while [ $(( ($(date +%s%N)-s)/1000000000 )) -lt 120 ]; do
		if [ $lister -lt 0 ] && ! ps | grep -q "[u]nzip -l"; then lister=$(ms $s); fi
		a=$(date +%s%N); timeout 30 hey Expander get Title of Window 0 >/dev/null; b=$(ms $a)
		[ $b -gt $worst ] && worst=$b
		if [ $lister -ge 0 ] && [ $b -lt 100 ]; then caught=$(ms $s); break; fi
		sleep 0.1
	done
	echo "$v: lister exited $lister ms, window caught up $caught ms, slowest answer $worst ms"
	killapp Expander
done
