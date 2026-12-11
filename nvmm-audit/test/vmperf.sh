#!/bin/sh
# vmperf.sh <variant> [accel] : performance of a real guest (Alpine, 4 vCPUs, 1 GB) under
# QEMU -accel <nvmm|tcg>, plus the same work natively on the host for comparison.
# Results in ~/nvmm/results/<variant>/vmperf-<accel>.txt
V=$1; A=${2:-nvmm}
R=~/nvmm/results/$V; mkdir -p $R
ISO=~/nvmm/vm/alpine-virt-3.25.0-x86_64.iso
N=vmperf-$A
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
	qemu-system-x86_64 -accel $A -smp 4 -m 1024 -nographic -no-reboot \
		-cdrom $ISO -boot d < $R/$N.in > $LOG 2>&1 &
	QPID=$!
	sleep 100000 > $R/$N.in & HOLD=$!
	if wait_for $LOG "login:" 600; then
		echo "boot to login: $(( $(now) - t0 )) s"
	else
		echo "no login prompt"; kill -9 $QPID $HOLD; exit 1
	fi
	send root; sleep 3
	step firsttouch 'dd if=/dev/zero of=/tmp/b bs=1M count=512'
	step retouch 'rm /tmp/b; dd if=/dev/zero of=/tmp/b bs=1M count=512'
	step sha256 'sha256sum /tmp/b'
	step sha256x4 'for i in 1 2 3 4; do sha256sum /tmp/b & done; wait'
	step timer 'for i in $(seq 200); do usleep 1000; done'
	step fork 'for i in $(seq 1000); do /bin/true; done'
	send "rm /tmp/b; echo BEGIN-serial; time seq 1 20000; echo END-serial"
	wait_for $LOG "^END-serial" 600 || echo "timeout in serial"
	send poweroff
	end=$(( $(now) + 60 )); while kill -0 $QPID 2>/dev/null && [ $(now) -lt $end ]; do sleep 1; done
	kill -9 $QPID 2>/dev/null; kill $HOLD 2>/dev/null
	# the guest's timings (busybox time prints "real 0m 1.23s")
	for s in firsttouch retouch sha256 sha256x4 timer fork serial; do
		echo "guest $s: $(sed -n "/^BEGIN-$s/,/^END-$s/p" $LOG | tr -d '\r' | grep -E '^real' | head -1)"
	done
	# the same work natively on the host
	cd /tmp
	ts=$(date +%s%N); dd if=/dev/zero of=/tmp/vmperf.b bs=1M count=512 2>/dev/null; te=$(date +%s%N)
	echo "host dd 512 MB to /tmp: $(( (te - ts) / 1000000 )) ms"
	ts=$(date +%s%N); sha256sum /tmp/vmperf.b > /dev/null; te=$(date +%s%N)
	echo "host sha256 512 MB: $(( (te - ts) / 1000000 )) ms"
	rm -f /tmp/vmperf.b
	ts=$(date +%s%N); i=0; while [ $i -lt 200 ]; do sleep 0.001; i=$((i + 1)); done; te=$(date +%s%N)
	echo "host 200 x sleep 1 ms: $(( (te - ts) / 1000000 )) ms"
} > $R/$N.txt 2>&1
cat $R/$N.txt
