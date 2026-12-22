#!/bin/sh
# F2 repro: delete a tun interface while /dev/tun/0 is open, then re-add it.
# Run on a RenkuOS test VM (it may leave the network stack in a bad state).
gifa=$1	# path to the getifaddrs lister
echo "== clean state"; $gifa | tail -1
ifconfig tun/0 10.98.0.1 netmask 255.255.0.0 up; echo "add=$?"
ls -l /dev/tun/0
# hold the device open in the background
( exec 3<> /dev/tun/0; sleep 20 ) &
holder=$!
sleep 1
ifconfig --delete tun/0; echo "delete while open=$?"
ifconfig tun/0 2>&1 | head -1
ls -l /dev/tun/ 2>&1
echo "== getifaddrs while held"; $gifa | tail -1
kill $holder; wait $holder 2>/dev/null; sleep 1
echo "== after the holder closed it"
ls -l /dev/tun/ 2>&1
$gifa | tail -1
ifconfig tun/0 10.98.0.1 netmask 255.255.0.0 up; echo "re-add=$?"
ifconfig tun/0 2>&1 | head -2
ifconfig --delete tun/0; echo "final delete=$?"
$gifa | tail -1
