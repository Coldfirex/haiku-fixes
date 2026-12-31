# t.sh <device>: runs on its own, restarts the VM at the end
cd ~/dfx || exit 1; D=$1; F=/boot/system/settings/network/interfaces; SVC=x-vnd.Haiku-net_server
slog() { cat /var/log/syslog.old /var/log/syslog.1 /var/log/syslog 2>/dev/null; }
ip4() { ifconfig $D | grep -i "inet addr: *[0-9]" | sed 's/.*addr: *//; s/,.*//' | tr -d ' '; }
pid() { ps | grep '/net_server' | grep -v grep | awk '{for(i=2;i<=NF;i++) if ($i ~ /^[0-9]+$/) {print $i; exit}}'; }
del() { for q in $(ip4); do ifconfig --delete $D inet $q; done; }
wack() { got=none; a0=$1; s0=$(date +%s); for i in $(seq 1 ${2:-35}); do sleep 2; [ $(slog | grep -c "Received DHCP_ACK") -gt $a0 ] && { got=ack; break; }; done; sleep 5
 echo "  RESULT $3: $got, waited $i x 2 s, address [$(ip4 | tr '\n' ' ')] $(./probe $D)"; }
use() { launch_roster stop $SVC > /dev/null 2>&1; for i in 1 2 3 4 5; do p=$(pid); [ -z "$p" ] && break; [ $i -gt 2 ] && kill $p; sleep 1; done
 a=$(slog | grep -c "Received DHCP_ACK"); nohup ~/dfx/out/$1/net_server >> log-$1.txt 2>&1 < /dev/null & sleep 1; [ -n "$2" ] || wack $a 35 "$1 start"
 echo "  running: $(ps | grep '/net_server' | grep -v grep | awk '{print $1}')"; }
again() { a=$(slog | grep -c "Received DHCP_ACK"); ifconfig $D auto-config; wack $a 35 "$1"; }
ifconfig $D; ./probe $D; cp $F orig 2>/dev/null || : > orig
for v in old new; do echo "== $v"; del; use $v; again "$v address kept"; for n in 1 2 3; do del; ./probe $D; again "$v address deleted $n"; done
 for n in 1 2 3; do again "$v repeat $n"; done; done
echo "== new, static address"; A=$(ip4 | head -1); { cat orig; printf '\ninterface %s {\n\taddress inet {\n\t\taddress %s\n\t\tmask 255.255.255.0\n\t}\n}\n' $D $A; } > t1; cp t1 $F; del; use new quiet; sleep 15
echo "  RESULT new static ($A): address [$(ip4 | tr '\n' ' ')] $(./probe $D)"
echo "== messages"; slog | grep -c "Could not add an empty address"; cp orig $F
echo "TEST END"; sync; sleep 3; shutdown -r -q
