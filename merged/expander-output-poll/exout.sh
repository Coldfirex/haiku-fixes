#!/bin/bash
# exout.sh: Expander output speed and password prompt, builds in ~/extest/<variant>/Expander.
A=~/extest; X=$A/eo
killapp() { for t in $(ps | awk -v n="$1" 'index($1, n) { for (i = 2; i <= NF; i++) if ($i ~ /^[0-9]+$/) { print $i; break } }'); do kill -9 $t; done; sleep 1; for t in $(ps | awk "/[e]xtest\/eo/ {for (i = 2; i <= NF; i++) if (\$i ~ /^[0-9]+$/) { print \$i; break }}"); do kill -9 $t; done; }
rm -rf $X; mkdir -p $X; cd $X
python3 -c "
import zipfile
with zipfile.ZipFile('big.zip','w') as z:
    for i in range(20000): z.writestr('d/f%05d.txt' % i, 'x')"
echo secret > s.txt; zip -q -P pw secret.zip s.txt
mkdir u0; s=$(date +%s%N); (cd u0 && unzip -o ../big.zip > /dev/null); e=$(date +%s%N); echo "unzip alone (listing to /dev/null): $(( (e-s)/1000000 )) ms"
for v in "$@"; do
	B=$A/$v/Expander; echo; echo "######## $v"; killapp Expander
	for r in 1 2; do
		rm -rf u; mkdir u
		s=$(date +%s%N); $B $X/big.zip $X/u >/dev/null 2>&1 & P=$!; sleep 2; timeout 5 hey Expander 'mEXP' of Window 0 >/dev/null
		while kill -0 $P 2>/dev/null; do sleep 0.2; [ $(( ($(date +%s%N)-s)/1000000000 )) -gt 300 ] && break; done
		e=$(date +%s%N); echo "run $r: big.zip expanded in $(( (e-s)/1000000 )) ms (incl. 2 s start), files: $(ls u/d 2>/dev/null | wc -l)"
		killapp Expander
	done
	rm -rf p; mkdir p
	$B $X/secret.zip $X/p >/dev/null 2>&1 & sleep 2; timeout 5 hey Expander 'mEXP' of Window 0 >/dev/null; sleep 3
	echo "password zip: windows: $(for i in 0 1 2; do timeout 3 hey Expander get Title of Window $i 2>/dev/null | grep -o '"[^"]*"' | head -1; done | tr '\n' ' ')"
	killapp Expander
done
echo "== done"
