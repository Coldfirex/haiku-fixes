#!/bin/bash
# stfix.sh: StyledEdit Find-window use-after-free and message-leak tests,
# for StyledEdit builds in ~/sttest/<variant>/StyledEdit.
A=~/sttest; T=~/appaud/t; cd $A
crashes() { grep -c "$1.*entered the debugger" /var/log/syslog; }
killapp() { for t in $(ps | awk -v n="$1" 'index($1, n) { for (i = 2; i <= NF; i++) if ($i ~ /^[0-9]+$/) { print $i; break } }'); do kill -9 $t; done; sleep 1; }
for v in "$@"; do
	B=$A/$v/StyledEdit
	echo; echo "######## $v"
	echo "== Find window of a closed document (guarded heap)"
	killapp StyledEdit; mkdir -p $A/st; printf 'foo a\n' > $A/st/a.txt; printf 'foo b\n' > $A/st/b.txt
	c0=$(crashes StyledEdit)
	env LD_PRELOAD=/boot/system/lib/libroot_debug.so MALLOC_DEBUG=g $B $A/st/a.txt $A/st/b.txt >/dev/null 2>&1 &
	sleep 4
	timeout 5 hey StyledEdit 'MEfi' of Window "a.txt" >/dev/null; sleep 1
	echo "windows with Find open: $(timeout 5 hey StyledEdit count Window | grep -o '[0-9]*' | tail -1)"
	timeout 5 hey StyledEdit 'MFcl' of Window "a.txt" >/dev/null; sleep 1
	echo "after closing a.txt: windows $(timeout 5 hey StyledEdit count Window | grep -o '[0-9]*' | tail -1)"
	timeout 5 hey StyledEdit 'msea' of Window "Find" >/dev/null 2>&1; sleep 3
	echo "new StyledEdit crashes: $(( $(crashes StyledEdit) - c0 ))"
	killapp StyledEdit
	echo "== Find still works on the other document (b.txt, guarded heap)"
	c0=$(crashes StyledEdit)
	env LD_PRELOAD=/boot/system/lib/libroot_debug.so MALLOC_DEBUG=g $B $A/st/a.txt $A/st/b.txt >/dev/null 2>&1 &
	sleep 4
	timeout 5 hey StyledEdit 'MEfi' of Window "b.txt" >/dev/null; sleep 1
	timeout 5 hey StyledEdit 'MFcl' of Window "a.txt" >/dev/null; sleep 1
	timeout 5 $T/stsend application/x-vnd.Haiku-StyledEdit Find msea 1 >/dev/null 2>&1; sleep 1
	echo "selection in b.txt after Find 'foo': $(timeout 5 hey StyledEdit get Selection of View "textview" of Window b.txt 2>&1 | tail -1)"
	echo "new StyledEdit crashes: $(( $(crashes StyledEdit) - c0 ))"
	killapp StyledEdit
	echo "== message leak per selection"
	printf 'foo a\n' > $A/st/a.txt
	$B $A/st/a.txt >/dev/null 2>&1 & sleep 3
	$T/stsend application/x-vnd.Haiku-StyledEdit a.txt SALL 1000
	$T/stsend application/x-vnd.Haiku-StyledEdit a.txt SALL 50000
	killapp StyledEdit
	echo "== Replace all in all windows"
	printf 'foo a\n' > $A/st/a.txt; printf 'foo b\n' > $A/st/b.txt
	$B $A/st/a.txt $A/st/b.txt >/dev/null 2>&1 & sleep 3
	timeout 20 $T/stsend application/x-vnd.Haiku-StyledEdit a.txt mrea 1 FindText=foo ReplaceText=bar casesens=false allwindows=true >/dev/null; sleep 1
	for f in a b; do echo "$f.txt text: $(timeout 5 hey StyledEdit get Text of View "textview" of Window $f.txt 2>&1 | grep -o '"[^"]*"' | tail -1)"; done
	killapp StyledEdit
done
echo "== done"
