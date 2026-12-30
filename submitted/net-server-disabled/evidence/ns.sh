# ns.sh use old|new : run that net_server.   ns.sh set <device> <disabled|static|none> [extra] : settings file.   ns.sh st <device>
cd ~/nsd; F=/boot/system/settings/network/interfaces; [ -e orig ] || { [ -f $F ] && cp $F orig || : > orig; }
pid() { ps | grep '/net_server' | grep -v grep | awk '{for(i=2;i<=NF;i++) if ($i ~ /^[0-9]+$/) {print $i; exit}}'; }
case $1 in
use) launch_roster stop x-vnd.Haiku-net_server > /dev/null 2>&1; for i in 1 2 3 4 5; do p=$(pid); [ -z "$p" ] && break; [ $i -gt 2 ] && kill $p; sleep 1; done
 [ -n "$3" ] && { ifconfig --delete $3 > /dev/null 2>&1; sleep 4; }
 [ -n "$4" ] && export NSFAIL=1
 nohup ~/nsd/out/$2/net_server >> ~/nsd/log-$2.txt 2>&1 < /dev/null & sleep 12
 echo "  running: $(ps | grep '/net_server' | grep -v grep | awk '{print $1}')";;
set) { cat orig; echo; case $3 in
 disabled) printf 'interface %s {\n\tdisabled true\n\taddress inet {\n\t\tauto_config true\n\t}\n}\n' $2;;
 static) printf 'interface %s {\n\taddress inet {\n\t\taddress 10.%s.0.60\n\t\tmask 255.255.255.0\n\t}\n}\n' $2 ${4:-77};;
 badmask) printf 'interface %s {\n\taddress inet {\n\t\taddress 10.78.0.60\n\t\tmask ffff::\n\t}\n}\n' $2;;
 mtuonly) printf 'interface %s {\n\tmtu 1400\n}\n' $2;;
 badaddr) printf 'interface %s {\n\taddress inet {\n\t\taddress 224.0.0.1\n\t\tmask 255.255.255.0\n\t}\n}\n' $2;;
 gone) printf 'interface /dev/net/gone/0 {\n\taddress inet {\n\t\taddress 10.77.0.60\n\t\tmask 255.255.255.0\n\t}\n}\n';;
 disabledmissing) printf 'interface %s {\n\tdisabled true\n}\ninterface /dev/net/gone/0 {\n\taddress inet {\n\t\taddress 10.77.0.77\n\t\tmask 255.255.255.0\n\t}\n}\n' $2;;
 esac; } > tmpf; cp tmpf $F;;
st) x=$(ifconfig $2 2>&1); if echo "$x" | grep -q "Hardware type"; then echo "  RESULT $3: exists, $(echo "$x" | grep -qw up && echo up || echo down), IPv4: $(echo "$x" | sed -n "s/^.*inet addr: *\\(.*\\)/\\1/p")"; else echo "  RESULT $3: does not exist"; fi;;
esac
