#!/bin/bash
# exstop.sh <variant>...: Stop 3 s into expanding big.zip, Hide contents 1 s into listing it:
# how long until the archiver is gone, and how long the window takes to answer then
A=~/extest; X=$A/eo
killapp() { for t in $(ps | awk -v n="$1" 'index($1, n) { for (i = 2; i <= NF; i++) if ($i ~ /^[0-9]+$/) { print $i; break } }'); do kill -9 $t; done; sleep 1; for t in $(ps | awk "/[e]xtest\/eo/ {for (i = 2; i <= NF; i++) if (\$i ~ /^[0-9]+$/) { print \$i; break }}"); do kill -9 $t; done; }
ms() { echo $(( ($(date +%s%N)-$1)/1000000 )); }
gone() { local s=$(date +%s%N); while ps | grep -q "$1"; do sleep 0.05; [ $(ms $s) -gt 120000 ] && { echo "STILL RUNNING"; return; }; done; ms $s; }
for v in "$@"; do
	B=$A/$v/Expander; killapp Expander
	rm -rf $X/st; mkdir $X/st
	$B $X/big.zip $X/st >/dev/null 2>&1 & sleep 2
	s=$(date +%s%N); timeout 5 hey Expander 'mEXP' of Window 0 >/dev/null; sleep 3
	(timeout 60 hey Expander 'mSTO' of Window 0 >/dev/null 2>&1 &); sleep 3
	timeout 10 hey Expander get Title of Window 1 2>/dev/null | grep -q result && al=yes || al=no
	timeout 10 hey Expander quit Window 1 >/dev/null 2>&1
	g=$(gone "[u]nzip -o .*big.zip")
	echo "$v stop+continue: alert shown $al, expansion finished $(ms $s) ms after start, files: $(ls $X/st/d 2>/dev/null | wc -l)"
	killapp Expander
	$B $X/big.zip >/dev/null 2>&1 & sleep 2
	timeout 5 hey Expander 'mSHO' of Window 0 >/dev/null; sleep 1
	a=$(date +%s%N); timeout 30 hey Expander 'mSHO' of Window 0 >/dev/null; r=$(ms $a)
	g=$(gone "[u]nzip -l .*big.zip")
	a=$(date +%s%N); timeout 30 hey Expander get Title of Window 0 >/dev/null; t=$(ms $a)
	echo "$v hide: request $r ms, lister gone after $g ms, then window answers in $t ms"
	killapp Expander
done
