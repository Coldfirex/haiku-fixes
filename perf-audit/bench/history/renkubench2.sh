#!/bin/bash
# renkubench2.sh <label>: second benchmark set, one pass: UDP iperf3 and the many-thread tests.
# Same output as renkubench.sh ("metric value"), in ~/bench/results2/<label>-<n>.txt.
# Test programs (~/bench/bin2) are built once, on the stock nightly, and used unchanged for every build.
LABEL=$1; B=~/bench; T=$B/bin2; mkdir -p $B/results2 $B/work
N=1; while [ -e $B/results2/$LABEL-$N.txt ]; do N=$((N+1)); done
OUT=$B/results2/$LABEL-$N.txt
put() { echo "$1 $2" >> $OUT; }
put meta.uname "$(uname -v | tr ' ' _)"
put meta.kernel "$(md5sum /boot/system/kernel_x86_64 | cut -c1-8)"
put meta.date "$(date -u +%Y-%m-%dT%H:%M:%SZ)"
stopall() { for p in $(ps | grep "$1" | grep -v grep | awk "{print \$(NF-3)}"); do kill $p 2>/dev/null; done; }

# UDP over loopback, 10 s each: received Mbit/s and loss in percent, from the receiver line.
udp() { # name, iperf3 arguments
	local n=$1; shift
	local l= t
	for t in 1 2 3; do	# own server for each test: one that reopens its listener can lose the next client
		iperf3 -s -1 -D > /dev/null 2>&1; sleep 1
		l="$(timeout 30 iperf3 -c 127.0.0.1 -u -t 10 -f m "$@" 2>&1 | grep receiver)"
		stopall iperf3; sleep 1; [ -n "$l" ] && break
		put udp.${n}_retry $t
	done
	put udp.${n}_mbit "$(echo "$l" | awk '{for (i=2;i<=NF;i++) if ($i=="Mbits/sec") print $(i-1)}')"
	put udp.${n}_loss "$(echo "$l" | sed -nE 's/.*\(([0-9.e+-]+)%\).*/\1/p')"
}
udp 60k -l 60000 -b 0
udp 60k_8g -l 60000 -b 8G
udp 60k_w1m -l 60000 -b 0 -w 1M
udp 8972 -l 8972 -b 0
udp 1472 -l 1472 -b 0
# One datagram each way, 8 threads, 30 s: receives that missed their wake-up (1 s stalls).
put udp.stalls "$($T/udploss 8 30 2>/dev/null | sed -nE 's/.* ([0-9]+) recv timeouts.*/\1/p')"

# Many threads: total operations a second at 1 and 8 threads.
scal() { $T/scal -t 3 -n "1 8" $1 2>/dev/null | awk -v t=$1 '$1==t {for (i=2;i<=NF;i++) if ($i ~ /^N=/) print "scal." t "_" substr($i,3), $(i+1)}' >> $OUT; }
for t in pread_own stat open_close; do scal $t; done
for n in 1 2 8; do put mt.mutex_$n "$($T/mtxbench mutex $n 3 100 200 | sed -nE 's/.*: *([0-9]+) ops.*/\1/p')"; put mt.rwlock_$n "$($T/rwbench rwlock $n 1000 3 | awk '{print $(NF-2)}')"; done
for n in 1 2; do put mt.signal_$n "$($T/sigscal $n k | awk '{print $(NF-1)}')"; done
$T/fdscan | awk '$1==0 || $1==8000 {print "fd.open_" $1, $2}' >> $OUT
for n in 1 8; do put app.frame_$n "$($T/appscal frame $n 3 | sed -nE 's/.*: ([0-9]+) ops.*/\1/p')"; done
# Wake-up delay (us) of a priority 15 thread woken every 2 ms while 8 priority 10 threads spin.
W="$($T/priowake 2000 8 2000 15 10 | head -1)"
put sched.wake_mean_us "$(echo "$W" | sed -nE 's/.*mean ([0-9]+) us.*/\1/p')"
put sched.wake_worst_us "$(echo "$W" | sed -nE 's/.*worst ([0-9]+) us.*/\1/p')"
# Unmap 8192 written mappings of one file page, us.
put vm.mapmany_us "$(timeout 300 $T/mapmany 8192 | sed -nE 's/.* in ([0-9]+) us/\1/p')"
echo "done $OUT"
