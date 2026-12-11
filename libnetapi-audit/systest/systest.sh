#!/bin/bash
# libnetapi system test, run inside a Proxmox snapshot that is rolled back
# afterwards. Phases:
#   systest.sh check <label>   - what the running system shows (any library)
#   systest.sh install <dir>   - put the fixed libbnetapi.so into non-packaged
#   systest.sh soak <minutes>  - load while the fixed library is in use
# Output goes to stdout; the caller saves it.

phase=$1; shift

loaded() {
	# Which libbnetapi each network-related team has mapped.
	for t in net_server Deskbar launch_daemon; do
		id=$(ps | awk -v n="$t" '$0 ~ n {for (i = 1; i <= NF; i++) if ($i ~ /^[0-9]+$/) {print $i; exit}}')
		[ -n "$id" ] || { echo "  $t: not running"; continue; }
		lib=$(listimage $id 2>/dev/null | grep -o '/[^ ]*libbnetapi.so' | head -1)
		echo "  $t (team $id): ${lib:-libbnetapi not loaded}"
	done
}

case $phase in
check)
	echo "======== check: $1 ($(date))"
	echo "--- libbnetapi in use:"; loaded
	echo "--- test IPv6 address on loop (fd00:1::1/52, fd00:2::1/126):"
	ifconfig loop inet6 add fd00:1::1 prefixlen 52 2>&1
	ifconfig loop inet6 add fd00:2::1 prefixlen 126 2>&1
	ifconfig loop 2>&1 | grep -i "inet6\|prefix"
	echo "--- ifconfig (all):"; ifconfig 2>&1 | grep -v "Receive\|Transmit\|bytes\|packets\|errors\|dropped\|collisions"
	echo "--- route:"; route 2>&1 | head -30
	echo "--- services: ssh reachable = this script runs over ssh; net_server services:"
	ps | grep -i "sshd\|telnetd\|ftpd" | grep -v grep | awk '{print "  " $1}'
	echo "--- DNS: getent-style lookups through BNetworkAddress:"
	for h in localhost github.com haiku-os.org nonexistent.invalid; do
		~/nltest/systest/resolve $h 2>&1
	done
	echo "--- pkgman refresh (DNS + HTTPS through the network kit):"
	timeout 180 pkgman refresh -y 2>&1 | tail -3; echo "(exit $?)"
	echo "--- net_server restart x3:"
	for i in 1 2 3; do
		launch_roster restart x-vnd.haiku-net_server 2>&1; sleep 8
		ps | grep -c "[n]et_server" | awk '{print "  net_server running:", $1}'
	done
	sleep 5
	ifconfig 2>&1 | grep -c "inet addr" | awk '{print "  interfaces with inet addr after restarts:", $1}'
	ping -c 2 8.8.8.8 2>&1 | tail -2
	echo "--- crashes in syslog since boot:"
	grep -i "debug_server\|crash\|segment violation\|panic" /var/log/syslog | tail -5
	;;
install)
	src=$1
	mkdir -p /boot/system/non-packaged/lib
	cp $src/libbnetapi.so /boot/system/non-packaged/lib/ && echo "installed $(ls -l /boot/system/non-packaged/lib/libbnetapi.so)"
	if [ -n "$2" ]; then
		mkdir -p /boot/system/non-packaged/lib/x86
		cp $2/libbnetapi.so /boot/system/non-packaged/lib/x86/ && echo "installed $(ls -l /boot/system/non-packaged/lib/x86/libbnetapi.so)"
	fi
	sync
	;;
disabled)
	# A service marked disabled must not start (net_server reads services
	# at start). Uses a throwaway listener on port 7777.
	f=/boot/system/settings/network/services
	cp -p $f ~/nltest/systest/services.orig
	printf 'service nltest_disabled {\n\tdisabled true\n\tfamily inet\n\tprotocol tcp\n\tport 7777\n\tlaunch /bin/cat\n}\n' >> $f
	launch_roster restart x-vnd.haiku-net_server; sleep 10
	echo "--- port 7777 listener with \"disabled true\" ($1):"
	netstat 2>/dev/null | grep -c ":7777" | awk '{print "  sockets on 7777:", $1, ($1 > 0 ? "(service STARTED)" : "(not started)")}'
	cp -p ~/nltest/systest/services.orig $f
	launch_roster restart x-vnd.haiku-net_server; sleep 10
	cmp -s ~/nltest/systest/services.orig $f && echo "  services file restored"
	;;
soak)
	minutes=$1
	end=$(( $(date +%s) + minutes * 60 ))
	n=0
	while [ $(date +%s) -lt $end ]; do
		ifconfig > /dev/null 2>&1; route > /dev/null 2>&1
		~/nltest/systest/resolve github.com > /dev/null 2>&1
		n=$((n + 1))
		[ $((n % 50)) = 0 ] && { launch_roster restart x-vnd.haiku-net_server; sleep 8; }
	done &
	loop=$!
	cd ~/nltest/stress 2>/dev/null || cd ~/nltest32/bin-gcc2
	timeout -s KILL $((minutes * 60 + 120)) ./dnsconc $((minutes * 60 / 2)) 2>&1 | tail -1
	timeout -s KILL 900 ./smsoak 4 150 4194304 2>&1 | tail -2
	wait $loop
	echo "soak: $n rounds of ifconfig/route/lookup, net_server restarted every 50"
	ps | grep -c "[n]et_server" | awk '{print "  net_server running:", $1}'
	echo "--- crashes in syslog:"
	grep -i "debug_server\|crash\|segment violation\|panic" /var/log/syslog | tail -5
	;;
esac
