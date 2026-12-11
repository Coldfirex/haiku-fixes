#!/bin/sh
# ndtest3.sh [n]: late resolver message. The negotiator pauses 3 s before sending (test-pause); during the pause a
# static profile is written and resolv.conf set to a marker. A stale resolver message replaces the marker.
P=/boot/home/ptest; D=/dev/net/virtio/0; F=/boot/system/settings/network/interfaces; L=/var/log/syslog
R=/boot/system/settings/network/resolv.conf
dhcp() { printf "interface $D {\n\taddress inet {\n\t\tauto_config\ttrue\n\t}\n}\n" > $F; }
stat_gw() { cp $P/interfaces.static $F; }
answers() { if timeout 5 hey application/x-vnd.haiku-net_server getsuites > /dev/null 2>&1; then echo yes; else echo NO; fi; }
st() { echo "addr=$(ifconfig $D | grep -o 'inet addr: [0-9.]*' | cut -d' ' -f3) $(ifconfig $D | grep -q auto-configured && echo auto || echo static) gw=$(route | grep -c '^ *0.0.0.0 *0.0.0.0') answers=$(answers) resolv=$(grep nameserver $R | awk '{print $2}' | tr '\n' ,)"; }
mark() { M=$(( $(wc -l < $L) + 1 )); }
since() { tail -n +$M $L | grep -a -E "$1" | sed 's/^.*\] //' | tr '\n' '|'; }
n=${1:-5}
cp $R /tmp/resolv.conf.keep
echo "=== start $(date)"; stat_gw; sleep 4
for v in resold resfix; do
	echo "=== $v"; $P/nsswap.sh $v | head -1; sleep 2
	for i in $(seq 1 $n); do
		stat_gw; sleep 5; mark; dhcp
		for t in $(seq 1 100); do since "DHCP test: sending" | grep -q sending && break; sleep 0.2; done
		stat_gw; printf "# marker\nnameserver 10.9.9.9\n" > $R; sleep 10
		echo "  $v $i (pause seen after ${t}x0.2s) $(st)"
	done
done
stat_gw; $P/nsswap.sh packaged | head -1; sleep 5; cp /tmp/resolv.conf.keep $R
echo "=== end $(date): $(st)"
