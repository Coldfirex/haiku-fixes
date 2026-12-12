#!/bin/sh
# mcstep6.sh RUN DELETES: IPv6 version of ~/mc/mcstep.sh. Adds fd00:250::133/64, starts mcloop6 (8 threads, always
# leave), deletes and re-adds the interface DELETES times, then checks the network, arp teardowns (= interface freed)
# and the syslog. Every step is synced to disk, so a hang shows where it happened.
L=/boot/home/al/v6/step-$1.log; D=/dev/net/virtio/0
mark=$(wc -l < /var/log/syslog)
st() { echo "$(date +%T) $*" >> $L; sync; }
v6() { ifconfig $D inet6 fd00:250::133 prefixlen 64 up >> $L 2>&1; }
readd() { ifconfig $D 192.168.250.133 255.255.255.0 up >> $L 2>&1; v6; ifconfig $D 2>/dev/null | grep -q "inet addr: 192.168.250.133"; }
rm -f $L; st "=== step run $1 deletes=$2 ipv6 $(md5sum /boot/home/config/non-packaged/add-ons/kernel/network/protocols/ipv6 | cut -c1-12)"
v6; st "ipv6: $(ifconfig $D | grep -i inet6 | tr -s ' ' | tr '\n' ' ')"
/boot/home/al/mcloop6 $D $((6 + $2 * 10)) 8 leave > /boot/home/al/v6/mcloop6-$1.out 2>&1 & loop=$!; st "mcloop6 started"
for k in $(seq 1 $2); do
	sleep 6
	st "delete $k: start"
	ifconfig --delete $D; st "delete $k: exit $?"
	sleep 4
	st "re-add $k: start"
	if readd; then st "re-add $k: ok"; else st "re-add $k: FAILED"; fi
done
wait $loop; st "$(cat /boot/home/al/v6/mcloop6-$1.out)"
sleep 3
ok=0; for t in $(seq 1 15); do ifconfig $D 2>/dev/null | grep -q "inet addr: 192.168.250.133" && { ok=1; break; }; readd && { ok=1; break; }; sleep 2; done
[ $ok = 1 ] && route add $D default gw 192.168.250.254 >/dev/null 2>&1
st "network: $([ $ok = 1 ] && echo up || echo LOST); ping: $(ping -c 2 192.168.250.254 2>&1 | grep -o '[0-9]* packets received')"
tail -n +$((mark + 1)) /var/log/syslog > /boot/home/al/v6/syslog-step-$1.txt
st "arp teardowns: $(grep -ac 'arptest: uninit_protocol' /boot/home/al/v6/syslog-step-$1.txt); KDL/PANIC/ASSERT: $(grep -acE 'KDL|PANIC|ASSERT' /boot/home/al/v6/syslog-step-$1.txt)"
st "=== done ok=$ok"
