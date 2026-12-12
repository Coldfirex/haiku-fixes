#!/bin/sh
# ctl.sh TAG V6(0|1): control: optional IPv6 address, delete the interface, re-add; no multicast at all.
L=/boot/home/al/v6/ctl-$1.log; D=/dev/net/virtio/0; mark=$(wc -l < /var/log/syslog)
st() { echo "$(date +%T) $*" >> $L; sync; }
rm -f $L; st "=== ctl $1 v6=$2"
[ "$2" = 1 ] && { ifconfig $D inet6 fd00:250::133 prefixlen 64 up >> $L 2>&1; st "ipv6: $(ifconfig $D | grep -i inet6 | tr -s ' ')"; }
sleep 3; ifconfig --delete $D; st "delete: exit $?"; sleep 4
ok=0; for t in $(seq 1 10); do ifconfig $D 192.168.250.133 255.255.255.0 up >> $L 2>&1 && { ok=1; break; }; sleep 2; done
st "re-add: ok=$ok after $t tries"; [ $ok = 1 ] && route add $D default gw 192.168.250.254 >/dev/null 2>&1
tail -n +$((mark + 1)) /var/log/syslog > /boot/home/al/v6/syslog-ctl-$1.txt
st "arp teardowns: $(grep -ac 'arptest: uninit_protocol' /boot/home/al/v6/syslog-ctl-$1.txt)"; st "=== done ok=$ok"
