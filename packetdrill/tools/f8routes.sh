#!/bin/sh
# F8 route source checks on tun/0: send one UDP datagram per case and
# print the source tcpdump sees; route delete must find each route.
send() { python3 -c "import socket; s=socket.socket(socket.AF_INET, socket.SOCK_DGRAM); s.sendto(b'x'*10, ('$1', 9))"; }
cap() { (timeout 4 tcpdump -n -l -i tun/0 -c 1 udp > /tmp/f8cap 2>/dev/null &); sleep 1; send $1; sleep 1; echo "  $2 -> $(grep -o 'IP [0-9.]*' /tmp/f8cap | head -1)"; }
~/pd/tuntest hold /dev/tun/0 60 > /dev/null 2>&1 &
H=$!; sleep 0.5
ifconfig tun/0 10.1.0.1 255.255.0.0 up
~/pd/addaddr tun/0 10.2.0.1 255.255.0.0
ifconfig tun/0 | grep inet
echo "case A: gateway on the second subnet"
route add tun/0 inet 192.0.2.0 prefixlen 24 gw 10.2.0.2 && cap 192.0.2.1 "expect 10.2.0.1"
route delete tun/0 inet 192.0.2.0 prefixlen 24 gw 10.2.0.2; echo "  delete=$?"
echo "case B: gateway on the first subnet"
route add tun/0 inet 198.51.100.0 prefixlen 24 gw 10.1.0.2 && cap 198.51.100.1 "expect 10.1.0.1"
route delete tun/0 inet 198.51.100.0 prefixlen 24 gw 10.1.0.2; echo "  delete=$?"
echo "case C: gateway on no subnet (first configured)"
route add tun/0 inet 203.0.113.0 prefixlen 24 gw 172.16.0.1 2>&1; echo "  add=$?"
route list | grep 203.0.113
route delete tun/0 inet 203.0.113.0 prefixlen 24 gw 172.16.0.1 2>&1; echo "  delete=$?"
echo "case D: unconfigured first address (packetdrill layout)"
ifconfig --delete tun/0
~/pd/tuntest hold /dev/tun/0 30 > /dev/null 2>&1 &
H2=$!; sleep 0.5
ifconfig tun/0 up
~/pd/addaddr tun/0 10.99.0.1 255.255.0.0
route add tun/0 inet 192.0.2.0 prefixlen 24 gw 10.99.0.2 && cap 192.0.2.1 "expect 10.99.0.1"
route delete tun/0 inet 192.0.2.0 prefixlen 24 gw 10.99.0.2; echo "  delete=$?"
echo "case E: first address configured after the route was added"
route add tun/0 inet 192.0.2.0 prefixlen 24 gw 10.99.0.2; echo "  add=$?"
ifconfig tun/0 10.99.0.5 255.255.0.0
ifconfig tun/0 | grep inet
cap 192.0.2.1 "route keeps 10.99.0.1"
route delete tun/0 inet 192.0.2.0 prefixlen 24 gw 10.99.0.2; echo "  delete=$?"
route list | grep -c 192.0.2.0
echo "routes left on tun/0: $(route list | grep -c 'tun/0')"
ifconfig --delete tun/0
kill $H $H2 2>/dev/null; wait 2>/dev/null
echo "default route: $(route list | grep 'D-----' | head -1)"
