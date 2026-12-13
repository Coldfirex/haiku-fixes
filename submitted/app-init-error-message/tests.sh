#!/bin/sh
# tests.sh <desktop|headless> <arch...>: run on the VM from ~/hlbe.
# Each check runs with the stock libbe and with ~/hlbe/<arch>/libbe.so.
cd ~/hlbe || exit 1
PHASE=$1; shift
run() { # $1 = arch, $2 = stock|fixed, rest = command
	a=$1; v=$2; shift 2
	if [ $a = x86 ]; then
		if [ $v = fixed ]; then pre='LIBRARY_PATH=$HOME/hlbe/x86:/boot/system/non-packaged/lib/x86:/boot/system/lib/x86'; else pre=; fi
		out=$(setarch x86 sh -c "timeout 20 env $pre $*" 2>&1); rc=$?
	else
		if [ $v = fixed ]; then
			out=$(timeout 20 env LIBRARY_PATH=$HOME/hlbe/$a:/boot/system/non-packaged/lib:/boot/system/lib sh -c "$*" 2>&1); rc=$?
		else
			out=$(timeout 20 sh -c "$*" 2>&1); rc=$?
		fi
	fi
	printf '%-6s %-5s %-45s rc=%-3s %s\n' "$a" "$v" "$*" "$rc" "$(echo "$out" | tr '\n' '|' | cut -c1-150)"
}
echo "== phase $PHASE, $(uname -a | cut -d' ' -f3-4), app_server: $(ps | grep -c 'servers/app_[s]erver')"
for a in "$@"; do
	for v in stock fixed; do
		run $a $v ./apptest-$a
		run $a $v ./apptest-$a badsig
		# single launch: the second instance must quit quietly with 0
		if [ $PHASE = desktop ]; then
			if [ $a = x86 ]; then
				if [ $v = fixed ]; then setarch x86 sh -c 'LIBRARY_PATH=$HOME/hlbe/x86:/boot/system/non-packaged/lib/x86:/boot/system/lib/x86 ./apptest-x86 stay 15' >/dev/null 2>&1 &
				else setarch x86 ./apptest-x86 stay 15 >/dev/null 2>&1 & fi
			elif [ $v = fixed ]; then LIBRARY_PATH=$HOME/hlbe/$a:/boot/system/non-packaged/lib:/boot/system/lib ./apptest-$a stay 15 >/dev/null 2>&1 &
			else ./apptest-$a stay 15 >/dev/null 2>&1 & fi
			sleep 3
			run $a $v "./apptest-$a #second-instance"
			wait
		fi
	done
done
# system tools, primary architecture only
a=$1; [ $a = x86 ] && exit 0
for v in stock fixed; do
	run $a $v version /boot/system/apps/StyledEdit
	run $a $v hey Tracker getsuites
	run $a $v clipboard -p
	run $a $v setvolume
	run $a $v screenmode
	[ $PHASE = desktop ] && run $a $v /boot/system/Deskbar
done
