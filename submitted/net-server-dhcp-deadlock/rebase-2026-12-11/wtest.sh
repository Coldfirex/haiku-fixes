#!/bin/sh
# W: DHCP lease, then static profile. resolv.conf starts as a generated-looking marker (net_server may replace it).
# The DHCP name servers must be written, then withdrawn when the profile turns static.
P=/boot/home/ptest; D=/dev/net/virtio/0; F=/boot/system/settings/network/interfaces; R=/boot/system/settings/network/resolv.conf
cp $R ~/nl2/t1130/resolv.conf.keep2
dhcp() { printf "interface $D {\n\taddress inet {\n\t\tauto_config\ttrue\n\t}\n}\n" > $F; }
stat_gw() { cp $P/interfaces.static $F; }
answers() { if timeout 5 hey application/x-vnd.haiku-net_server getsuites > /dev/null 2>&1; then echo yes; else echo NO; fi; }
st() { echo "$(ifconfig $D | grep -q auto-configured && echo auto || echo static) answers=$(answers) resolv=$(grep nameserver $R | awk '{print $2}' | tr '\n' ,)"; }
for v in main fix strict; do
	stat_gw; $P/nsswap.sh rb$v > /dev/null; sleep 3
	for i in 1 2 3; do
		stat_gw; sleep 5; printf "# Added automatically by net_server\nnameserver 10.9.9.9\n" > $R
		dhcp; sleep 15; a=$(st)
		stat_gw; sleep 8; b=$(st)
		echo "  rb$v W$i after DHCP: $a | after static: $b"
	done
done
stat_gw; $P/nsswap.sh packaged | head -1; sleep 5; cp ~/nl2/t1130/resolv.conf.keep2 $R
echo "end: $(ifconfig $D | grep -o 'inet addr: [0-9.]*') $(st)"
