#!/bin/sh
# ndtest.sh VARIANT ROUNDS: net_server DHCP deadlock test (VARIANT = ~/ptest/net_server_VARIANT).
# A: original repro (static no-gw, 6 s, DHCP profile) per round.
# B: DHCP profile rewritten at random 0-3 s intervals, 10 times, then settle.
# C: DHCP profile, then static profile after 0-3 s: static must win (no auto-configured flag).
P=/boot/home/ptest; D=/dev/net/virtio/0; F=/boot/system/settings/network/interfaces
dhcp() { printf "interface $D {\n\taddress inet {\n\t\tauto_config\ttrue\n\t}\n}\n" > $F; }
stat_nogw() { printf "interface $D {\n\taddress inet {\n\t\taddress\t192.168.250.133\n\t\tmask\t255.255.255.0\n\t}\n}\n" > $F; }
stat_gw() { cp $P/interfaces.static $F; }
answers() { if timeout 5 hey application/x-vnd.haiku-net_server getsuites > /dev/null 2>&1; then echo yes; else echo NO; fi; }
ac() { ifconfig $D | grep -q auto-configured && echo auto || echo static; }
rnd() { echo $(( $(od -An -N2 -tu2 /dev/urandom) % ${1} )); }
ms() { s=$(rnd $1); sleep $(( s / 1000 )).$(printf %03d $(( s % 1000 ))); }
v=$1; n=${2:-5}; a=0; b=0; c=0
echo "=== $v, $n rounds, $(date)"
stat_gw; $P/nsswap.sh $v | head -1
for i in $(seq 1 $n); do
	stat_nogw; sleep 6; dhcp; sleep 15
	r=$(answers); s=$(ac); [ $r = yes ] && [ $s = auto ] && a=$((a+1))
	echo "  A$i answers=$r $s"
	[ $r = yes ] || { echo "  hung in A, restarting"; stat_gw; $P/nsswap.sh $v > /dev/null; continue; }
	for k in $(seq 1 10); do dhcp; ms 3000; done; sleep 15
	r=$(answers); s=$(ac); [ $r = yes ] && [ $s = auto ] && b=$((b+1))
	echo "  B$i answers=$r $s"
	[ $r = yes ] || { echo "  hung in B, restarting"; stat_gw; $P/nsswap.sh $v > /dev/null; continue; }
	stat_gw; sleep 4; dhcp; ms 3000; stat_gw; sleep 20
	r=$(answers); s=$(ac); [ $r = yes ] && [ $s = static ] && c=$((c+1))
	echo "  C$i answers=$r $s gw=$(route | grep -c '^ *0.0.0.0 *0.0.0.0')"
	[ $r = yes ] || { echo "  hung in C, restarting"; stat_gw; $P/nsswap.sh $v > /dev/null; }
done
echo "=== $v: A $a/$n, B $b/$n, C $c/$n ok"
