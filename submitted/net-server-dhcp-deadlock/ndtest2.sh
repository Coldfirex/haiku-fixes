#!/bin/sh
# ndtest2.sh: follow-up tests of the net_server DHCP fix. Base profile: static .133 with gateway.
# F (VARIANTS failmain failfix): DHCP always fails -> link-local fallback must be applied.
# D (VARIANTS dropfix dropnocheck): negotiator pauses 3 s before sending; static profile written in the pause.
#   Static must win; dropfix must log "dropped stale".
P=/boot/home/ptest; D=/dev/net/virtio/0; F=/boot/system/settings/network/interfaces; L=/var/log/syslog
dhcp() { printf "interface $D {\n\taddress inet {\n\t\tauto_config\ttrue\n\t}\n}\n" > $F; }
stat_gw() { cp $P/interfaces.static $F; }
answers() { if timeout 5 hey application/x-vnd.haiku-net_server getsuites > /dev/null 2>&1; then echo yes; else echo NO; fi; }
st() { echo "addr=$(ifconfig $D | grep -o 'inet addr: [0-9.]*' | cut -d' ' -f3) $(ifconfig $D | grep -q auto-configured && echo auto || echo static) gw=$(route | grep -c '^ *0.0.0.0 *0.0.0.0') answers=$(answers)"; }
mark() { M=$(( $(wc -l < $L) + 1 )); }
since() { tail -n +$M $L | grep -a -E "$1" | sed 's/^.*\] //' | tr '\n' '|'; }
n=${1:-3}
echo "=== start $(date)"; stat_gw; sleep 4
for v in failmain failfix; do
	echo "=== F $v"; $P/nsswap.sh $v | head -1; sleep 2
	for i in $(seq 1 $n); do
		stat_gw; sleep 5; mark; dhcp; sleep 12
		echo "  F$i $(st) log: $(since 'net_server test|DHCP failed|DHCP status')"
	done
done
for v in dropfix dropnocheck; do
	echo "=== D $v"; $P/nsswap.sh $v | head -1; sleep 2
	for i in $(seq 1 $((n+2))); do
		stat_gw; sleep 5; mark; dhcp
		for t in $(seq 1 100); do since "DHCP test: sending" | grep -q sending && break; sleep 0.2; done
		stat_gw; sleep 10
		echo "  D$i (pause seen after ${t}x0.2s) $(st) log: $(since 'net_server test')"
	done
done
stat_gw; $P/nsswap.sh packaged; sleep 5
echo "=== end $(date): $(st)"
