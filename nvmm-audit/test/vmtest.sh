#!/bin/sh
# vmtest.sh <variant> <test> [count] : real guests under QEMU -accel nvmm on the laptop.
# tests: boot  - boot Alpine (4 vCPUs, 1 GB), log in, workload, poweroff; count times
#        kill  - boot, start the workload, SIGKILL qemu in the middle; count times
#        multi - three VMs at once, each boot + workload + poweroff
# Logs and a summary in ~/nvmm/results/<variant>/vm-<test>*.
V=$1; T=$2; N=${3:-3}
R=~/nvmm/results/$V; mkdir -p $R
ISO=~/nvmm/vm/alpine-virt-3.25.0-x86_64.iso
WORK='for r in 1 2 3 4 5 6 7 8 9 10; do for i in 1 2 3 4; do (dd if=/dev/zero of=/tmp/f$i bs=1M count=150 2>/dev/null; sha256sum /tmp/f$i >/dev/null; rm /tmp/f$i) & done; wait; done; echo WORKLOAD-DONE'

now() { date +%s; }

# wait_for <log> <pattern> <seconds> : 0 when the pattern shows up in time
wait_for() {
	end=$(( $(now) + $3 ))
	while [ $(now) -lt $end ]; do
		grep -q "$2" "$1" 2>/dev/null && return 0
		sleep 1
	done
	return 1
}

# start_vm <name> : qemu in the background, its serial console on fifo <name>.in
start_vm() {
	rm -f $R/$1.in; mkfifo $R/$1.in
	qemu-system-x86_64 -accel nvmm -smp 4 -m 1024 -nographic -no-reboot \
		-cdrom $ISO -boot d < $R/$1.in > $R/$1.log 2>&1 &
	echo $! > $R/$1.pid
	# keep the fifo open for writing
	sleep 100000 > $R/$1.in &
	echo $! > $R/$1.holder
}

send() { printf '%s\r' "$2" > $R/$1.in; }

stop_holder() { kill $(cat $R/$1.holder) 2>/dev/null; }

# boot_run <name> : boot, log in, workload, poweroff. Prints one result line.
boot_run() {
	t0=$(now)
	start_vm $1
	if ! wait_for $R/$1.log "login:" 180; then
		echo "$1: FAIL no login prompt after 180 s"; kill -9 $(cat $R/$1.pid); stop_holder $1; return 1
	fi
	tb=$(( $(now) - t0 ))
	send $1 root; sleep 3
	send $1 "$WORK"
	if ! wait_for $R/$1.log "^WORKLOAD-DONE" 300; then
		echo "$1: FAIL workload not done after 300 s"; kill -9 $(cat $R/$1.pid); stop_holder $1; return 1
	fi
	tw=$(( $(now) - t0 - tb ))
	send $1 poweroff
	pid=$(cat $R/$1.pid)
	end=$(( $(now) + 60 ))
	while kill -0 $pid 2>/dev/null && [ $(now) -lt $end ]; do sleep 1; done
	stop_holder $1
	if kill -0 $pid 2>/dev/null; then
		echo "$1: FAIL qemu still running 60 s after poweroff"; kill -9 $pid; return 1
	fi
	echo "$1: ok boot ${tb} s, workload ${tw} s, poweroff ok"
}

kill_run() {
	start_vm $1
	if ! wait_for $R/$1.log "login:" 180; then
		echo "$1: FAIL no login prompt"; kill -9 $(cat $R/$1.pid); stop_holder $1; return 1
	fi
	send $1 root; sleep 3
	send $1 "$WORK"
	sleep $(( 2 + $2 % 5 ))
	pid=$(cat $R/$1.pid)
	kill -9 $pid
	end=$(( $(now) + 15 ))
	while kill -0 $pid 2>/dev/null && [ $(now) -lt $end ]; do sleep 1; done
	stop_holder $1
	if kill -0 $pid 2>/dev/null; then
		echo "$1: FAIL qemu alive 15 s after SIGKILL"; return 1
	fi
	echo "$1: ok killed mid-workload"
}

{
	date; uname -v; cat ~/nvmm/current-variant
	~/nvmm/nvstress usage
	fail=0
	case $T in
	boot)
		i=1; while [ $i -le $N ]; do boot_run vm-boot$i || fail=$((fail + 1)); i=$((i + 1)); done;;
	kill)
		i=1; while [ $i -le $N ]; do kill_run vm-kill$i $i || fail=$((fail + 1)); i=$((i + 1)); done;;
	multi)
		for v in a b c; do boot_run vm-multi$v > $R/vm-multi$v.result & done
		wait
		cat $R/vm-multi?.result
		fail=$(grep -c FAIL $R/vm-multi?.result | awk -F: '{s += $NF} END {print s}');;
	esac
	sleep 2
	~/nvmm/nvstress usage
	echo "RESULT: $([ $fail -eq 0 ] && echo ok || echo "FAIL ($fail)")"
} > $R/vm-$T.txt 2>&1
cat $R/vm-$T.txt
