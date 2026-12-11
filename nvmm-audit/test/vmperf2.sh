#!/bin/sh
# vmperf2.sh <variant> <smp> : follow-up guest timings (timer, fork, IPIs, sha256 repeats), vCPU count given.
# QEMU -accel <nvmm|tcg>, plus the same work natively on the host for comparison.
# Results in ~/nvmm/results/<variant>/vmperf-<accel>.txt
V=$1; SMP=${2:-4}; A=nvmm
R=~/nvmm/results/$V; mkdir -p $R
ISO=~/nvmm/vm/alpine-virt-3.25.0-x86_64.iso
N=vmperf2-smp$SMP
LOG=$R/$N.log

now() { date +%s; }
wait_for() {
	end=$(( $(now) + $3 ))
	while [ $(now) -lt $end ]; do
		grep -q "$2" "$1" 2>/dev/null && return 0
		sleep 1
	done
	return 1
}
send() { printf '%s\r' "$1" > $R/$N.in; }

# step <marker> <command> : run a timed command in the guest, wait for its end marker
step() {
	send "echo BEGIN-$1; time sh -c '$2 >/dev/null 2>&1'; echo END-$1"
	wait_for $LOG "^END-$1" 600 || echo "timeout in $1"
}

{
	date; uname -v; cat ~/nvmm/current-variant; echo "accel $A"
	rm -f $R/$N.in; mkfifo $R/$N.in
	t0=$(now)
	qemu-system-x86_64 -accel $A -smp $SMP -m 1024 -nographic -no-reboot \
		-cdrom $ISO -boot d < $R/$N.in > $LOG 2>&1 &
	QPID=$!
	sleep 100000 > $R/$N.in & HOLD=$!
	if wait_for $LOG "login:" 600; then
		echo "boot to login: $(( $(now) - t0 )) s"
	else
		echo "no login prompt"; kill -9 $QPID $HOLD; exit 1
	fi
	send root; sleep 3
	step fill 'dd if=/dev/zero of=/tmp/b bs=1M count=256'
	step sha1 'sha256sum /tmp/b'
	step sha2 'sha256sum /tmp/b'
	step sha3 'sha256sum /tmp/b'
	step timer 'for i in $(seq 200); do usleep 1000; done'
	step timer10 'for i in $(seq 100); do usleep 10000; done'
	step fork 'for i in $(seq 1000); do /bin/true; done'
	step spawnloop 'i=0; while [ $i -lt 100000 ]; do i=$((i+1)); done'
	send "echo BEGIN-serial; time seq 1 20000; echo END-serial"
	wait_for $LOG "^END-serial" 600 || echo "timeout in serial"
	send "cat /proc/interrupts | grep -E \"LOC|RES|CAL|TLB\"; echo IRQ-DONE"
	wait_for $LOG "^IRQ-DONE" 30
	send poweroff
	end=$(( $(now) + 60 )); while kill -0 $QPID 2>/dev/null && [ $(now) -lt $end ]; do sleep 1; done
	kill -9 $QPID 2>/dev/null; kill $HOLD 2>/dev/null
	# the guest's timings (busybox time prints "real 0m 1.23s")
	for s in fill sha1 sha2 sha3 timer timer10 fork spawnloop serial; do
		echo "guest $s: $(sed -n "/^BEGIN-$s/,/^END-$s/p" $LOG | tr -d '\r' | grep -E '^real' | head -1)"
	done
	sed -n "/LOC:/p;/RES:/p;/CAL:/p;/TLB:/p" $LOG | tr -d "\r" | tail -4
} > $R/$N.txt 2>&1
cat $R/$N.txt
