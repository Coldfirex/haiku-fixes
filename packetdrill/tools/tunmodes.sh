#!/bin/sh
# Each mode: create tun/0, start tuntest on it, delete the interface after 2 s,
# then give tuntest up to 10 s to return. Then check that tun/0 can be re-added.
T=~/pd/tuntest
for mode in read poll write hold; do
	echo "=== $mode"
	ifconfig tun/0 10.98.0.1 netmask 255.255.0.0 up || echo "add failed"
	$T $mode /dev/tun/0 4 > /tmp/tt.$mode 2>&1 &
	pid=$!
	sleep 2
	ifconfig --delete tun/0; echo "delete=$?"
	i=0; while kill -0 $pid 2>/dev/null && [ $i -lt 10 ]; do sleep 1; i=$((i+1)); done
	if kill -0 $pid 2>/dev/null; then
		echo "STILL RUNNING after 10 s (thread state:)"
		ps -a | grep -A3 tuntest | head -5
		kill $pid; sleep 1
	fi
	cat /tmp/tt.$mode
	ls /dev/tun/ | tr '\n' ' '; echo "(dev/tun)"
done
echo "=== re-add"
ifconfig tun/0 10.98.0.1 netmask 255.255.0.0 up; echo "re-add=$?"
ifconfig --delete tun/0; echo "delete=$?"
~/pd/gifa | tail -1
