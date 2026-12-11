#!/bin/sh
# Runtime tests of the rebased PR 1130 on VM 108. Ends on the packaged net_server, static .133 profile,
# resolv.conf restored.
P=/boot/home/ptest; D=/dev/net/virtio/0; F=/boot/system/settings/network/interfaces; R=/boot/system/settings/network/resolv.conf
for v in main fix strict; do cp ~/nl2/t1130/obj-$v/net_server $P/net_server_rb$v; done
cp $R ~/nl2/t1130/resolv.conf.keep
dhcp() { printf "interface $D {\n\taddress inet {\n\t\tauto_config\ttrue\n\t}\n}\n" > $F; }
stat_gw() { cp $P/interfaces.static $F; }
answers() { if timeout 5 hey application/x-vnd.haiku-net_server getsuites > /dev/null 2>&1; then echo yes; else echo NO; fi; }
st() { echo "addr=$(ifconfig $D | grep -o 'inet addr: [0-9.]*' | cut -d' ' -f3) $(ifconfig $D | grep -q auto-configured && echo auto || echo static) gw=$(route | grep -c '^ *0.0.0.0 *0.0.0.0') answers=$(answers) resolv=$(grep nameserver $R | awk '{print $2}' | tr '\n' ,)"; }
echo "=== starts: $(for v in main fix strict; do $P/nsswap.sh rb$v | head -1 | sed "s/^/rb$v: /"; done)"
stat_gw; sleep 3
echo "=== W: DHCP lease, then static profile: the DHCP name servers must be written, then withdrawn"
for v in main fix strict; do
	$P/nsswap.sh rb$v > /dev/null; sleep 2
	for i in 1 2 3; do
		stat_gw; sleep 5; printf "# marker\nnameserver 10.9.9.9\n" > $R
		dhcp; sleep 15; a=$(st)
		stat_gw; sleep 8; b=$(st)
		echo "  rb$v W$i after DHCP: $a"
		echo "  rb$v W$i after static: $b"
	done
done
echo "=== ndtest A/B/C"
sh $P/ndtest.sh rbmain 2
sh $P/ndtest.sh rbfix 5
stat_gw; $P/nsswap.sh packaged | head -1; sleep 5; cp ~/nl2/t1130/resolv.conf.keep $R
echo "=== end $(date): $(st)"
