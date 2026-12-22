#!/bin/sh
# 300 cycles: create tun/N (N = 0..3), open it with tuntest in a random mode,
# delete the interface at a random point (before, while or after use),
# check every 50 cycles that nothing is left and getifaddrs() works.
T=~/pd/tuntest
mem() { sysinfo -mem 2>/dev/null | grep -i "used" | head -1; }
echo "start: $(mem)"
fail=0
for i in $(seq 1 300); do
	n=$((i % 4)); dev=tun/$n
	ifconfig $dev 10.9$n.0.1 netmask 255.255.0.0 up > /dev/null 2>&1 || { echo "cycle $i: add $dev failed"; fail=$((fail+1)); continue; }
	case $((RANDOM % 4)) in 0) m=read;; 1) m=poll;; 2) m=write;; 3) m=hold;; esac
	$T $m /dev/$dev 1 > /tmp/ts.out 2>&1 &
	pid=$!
	case $((RANDOM % 3)) in 0) ;; 1) sleep 0.2;; 2) sleep 1.2;; esac
	ifconfig --delete $dev > /dev/null 2>&1 || { echo "cycle $i: delete $dev failed"; fail=$((fail+1)); }
	j=0; while kill -0 $pid 2>/dev/null && [ $j -lt 40 ]; do sleep 0.25; j=$((j+1)); done
	if kill -0 $pid 2>/dev/null; then echo "cycle $i ($m): tuntest still running"; kill $pid; fail=$((fail+1)); fi
	if [ $((i % 50)) = 0 ]; then
		left=$(ls /dev/tun/ 2>/dev/null | wc -l)
		echo "cycle $i: /dev/tun entries $left, getifaddrs $(~/pd/gifa | tail -1), $(mem)"
	fi
done
echo "failures: $fail"
