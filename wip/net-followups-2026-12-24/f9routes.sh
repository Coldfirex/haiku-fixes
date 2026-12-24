#!/bin/sh
# Follow-up checks for #1794 on tun/0 (run after f8routes.sh):
# F: the first address unconfigured to 0.0.0.0 must not be a route source.
# G: route delete of a default route with a wrong gateway must fail and
#    leave the default route of the other address; the right gateway works.
send() { python3 -c "import socket; s=socket.socket(socket.AF_INET, socket.SOCK_DGRAM); s.sendto(b'x'*10, ('$1', 9))"; }
cap() { (timeout 4 tcpdump -n -l -i tun/0 -c 1 udp > /tmp/f9cap 2>/dev/null &); sleep 1; send $1; sleep 1; echo "  $2 -> $(grep -o 'IP [0-9.]*' /tmp/f9cap | head -1)"; }
~/pd/tuntest hold /dev/tun/0 60 > /dev/null 2>&1 &
H=$!; sleep 0.5
echo "case F: first address unconfigured to 0.0.0.0"
ifconfig tun/0 10.1.0.1 255.255.0.0 up
~/pd/addaddr tun/0 10.2.0.1 255.255.0.0
~/pd/setaddr tun/0 0.0.0.0; echo "  setaddr 0.0.0.0: $?"
ifconfig tun/0 | grep inet
route add tun/0 inet 203.0.113.0 prefixlen 24 gw 172.16.0.1 2>&1; echo "  add=$?"
cap 203.0.113.1 "expect 10.2.0.1 (not 0.0.0.0)"
route delete tun/0 inet 203.0.113.0 prefixlen 24 gw 172.16.0.1 2>&1; echo "  delete=$?"
ifconfig --delete tun/0
~/pd/tuntest hold /dev/tun/0 60 > /dev/null 2>&1 &
H2=$!; sleep 0.5
echo "case G: default route delete with a wrong gateway"
ifconfig tun/0 10.1.0.1 255.255.0.0 up
~/pd/addaddr tun/0 10.2.0.1 255.255.0.0
route add tun/0 default gw 10.1.0.2 2>&1; echo "  add default gw 10.1.0.2: $?"
echo "  tun/0 default routes: $(route list | grep 'tun/0' | grep -c 'D-')"
route delete tun/0 default gw 10.2.0.9 2>&1; echo "  delete with gw 10.2.0.9 (wrong, other subnet): $? (expect failure)"
echo "  tun/0 default routes after the wrong delete: $(route list | grep 'tun/0' | grep -c 'D-') (expect 1)"
route delete tun/0 default gw 10.1.0.2 2>&1; echo "  delete with gw 10.1.0.2: $? (expect 0)"
echo "  tun/0 default routes at the end: $(route list | grep 'tun/0' | grep -c 'D-') (expect 0)"
ifconfig --delete tun/0
kill $H $H2 2>/dev/null; wait 2>/dev/null
echo "default route: $(route list | grep 'D-----' | head -1)"
echo F9-END
