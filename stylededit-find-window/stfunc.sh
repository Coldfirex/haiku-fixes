#!/bin/bash
# stfunc.sh: Find (through the Find window) and Replace all still work, for
# StyledEdit builds in ~/sttest/<variant>/StyledEdit. Reads the saved files.
A=~/sttest; T=~/appaud/t; SIG=application/x-vnd.Haiku-StyledEdit; cd $A
killapp() { for t in $(ps | awk -v n="$1" 'index($1, n) { for (i = 2; i <= NF; i++) if ($i ~ /^[0-9]+$/) { print $i; break } }'); do kill -9 $t; done; sleep 1; }
crashes() { grep -c "$1.*entered the debugger" /var/log/syslog; }
for v in "$@"; do
	B=$A/$v/StyledEdit
	echo; echo "######## $v"
	echo "== Find window of b.txt, after a.txt was closed (b.txt 'foo foo b'; expect '  b')"
	killapp StyledEdit; c0=$(crashes StyledEdit)
	printf 'foo a\n' > st/a.txt; printf 'foo foo b\n' > st/b.txt
	env LD_PRELOAD=/boot/system/lib/libroot_debug.so MALLOC_DEBUG=g $B $A/st/a.txt $A/st/b.txt >/dev/null 2>&1 & sleep 4
	S() { timeout 10 $T/stsend $SIG "$@" > /dev/null 2>&1; sleep 1; }
	S b.txt msea 1 findtext=foo casesens=false wrap=true backsearch=false
	S b.txt CCUT 1
	S b.txt MEfi 1
	S a.txt MFcl 1
	S Find msea 1
	S b.txt CCUT 1
	S b.txt MSav 1
	echo "b.txt now: '$(cat st/b.txt)'  new crashes: $(( $(crashes StyledEdit) - c0 ))"
	killapp StyledEdit
	echo "== Replace all in all windows (expect 'bar a', 'bar b')"
	printf 'foo a\n' > st/a.txt; printf 'foo b\n' > st/b.txt
	$B $A/st/a.txt $A/st/b.txt >/dev/null 2>&1 & sleep 3
	S a.txt mrea 1 FindText=foo ReplaceText=bar casesens=false allwindows=true
	S a.txt MSav 1; S b.txt MSav 1
	echo "a.txt '$(cat st/a.txt)', b.txt '$(cat st/b.txt)'"
	timeout 10 $T/mccpu StyledEdit 1000 3 | tail -1 | cut -c1-60
	killapp StyledEdit
done
echo "== done"
