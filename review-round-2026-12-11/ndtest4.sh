#!/bin/sh
# ndtest4.sh [n]: an ordinary DHCP lease (no profile change) must still write resolv.conf. resolv.conf set to a marker,
# DHCP profile written, wait 15 s: the marker must be replaced by the DHCP server's name servers.
P=/boot/home/ptest; D=/dev/net/virtio/0; F=/boot/system/settings/network/interfaces; R=/boot/system/settings/network/resolv.conf
dhcp() { printf "interface $D {\n\taddress inet {\n\t\tauto_config\ttrue\n\t}\n}\n" > $F; }
stat_gw() { cp $P/interfaces.static $F; }
st() { echo "addr=$(ifconfig $D | grep -o 'inet addr: [0-9.]*' | cut -d' ' -f3) $(ifconfig $D | grep -q auto-configured && echo auto || echo static) resolv=$(grep nameserver $R | awk '{print $2}' | tr '\n' ,)"; }
n=${1:-3}; cp $R /tmp/resolv.conf.keep
for v in resfix; do $P/nsswap.sh $v | head -1; sleep 2
	for i in $(seq 1 $n); do stat_gw; sleep 5; printf "# marker\nnameserver 10.9.9.9\n" > $R; dhcp; sleep 15; echo "  $v dhcp $i: $(st)"; done
done
stat_gw; $P/nsswap.sh packaged | head -1; sleep 5; cp /tmp/resolv.conf.keep $R; echo "end: $(st)"
