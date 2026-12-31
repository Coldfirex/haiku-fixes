# sn.sh <old|patch|new> <case> <device> : write the settings, start that net_server, show the join requests
cd ~/nsd; G=/boot/system/settings/network; D=$3; [ -e orig ] || { [ -f $G/interfaces ] && cp $G/interfaces orig || : > orig; }
pid() { ps | grep "/$1" | grep -v grep | awk '{for(i=2;i<=NF;i++) if ($i ~ /^[0-9]+$/) {print $i; exit}}'; }
block() { cat orig; printf '\ninterface %s {\n\taddress inet {\n\t\tauto_config true\n\t}\n%s}\n' $D "$1"; }
launch_roster stop x-vnd.Haiku-net_server > /dev/null 2>&1
for i in 1 2 3 4 5; do p=$(pid net_server); [ -z "$p" ] && break; [ $i -gt 2 ] && kill $p; sleep 1; done
[ -n "$(pid net_server)" ] && echo "  OLD NET_SERVER STILL RUNNING"
p=$(pid fakewpa); [ -n "$p" ] && kill $p; sleep 1
A1=02:00:00:00:00:01; A2=02:00:00:00:00:02; I=; W=; AIR=; LATE=
case $2 in
later) I='	network Home
'; LATE="Home 0 $A1";;
two) I='	network First
	network Second
'; AIR="Second 0 $A2
First 0 $A1";;
order) I='	network Home
'; W='network Other
network Home
'; AIR="Other 0 $A2
Home 0 $A1";;
password) I='	network Home
'; W='network Other
network Home {
	password secret12
	authentication wpa2
}
'; AIR="Other 0 $A2
Home 3 $A1";;
mac) I="	network Home {
		mac $A2
	}
"; W='network Home {
	password secret12
	authentication wpa2
}
'; AIR="Home 3 $A1
Home 3 $A2";;
nopassword) I='	network Locked
'; W='network Other
'; AIR="Locked 3 $A1
Other 0 $A2";;
renamed) I="	network Home {
		mac $A1
	}
"; W='network Home {
	password secret12
	authentication wpa2
}
'; AIR="Guest 3 $A1";;
wep) I="	network Old
"; W="network Other
"; AIR="Old 9 $A1
Other 0 $A2";;
savedwep) W="network Old
"; AIR="Old 9 $A1";;
away) I='	network Home
'; W='network Other
'; AIR="Other 0 $A2";;
noblock) W='network Other
network Home
'; AIR="Home 0 $A1
Other 0 $A2";;
esac
block "$I" > tmpf; cp tmpf $G/interfaces; printf '%s' "$W" > $G/wireless_networks; printf '%s\n' "$AIR" > air; rm -f joins.txt ns.txt
if [ -z "$REAL" ]; then nohup ./fakewpa > joins.txt 2>&1 < /dev/null & sleep 2; [ -n "$(pid fakewpa)" ] || echo "  FAKE NOT RUNNING"; fi
SIMWLAN=$D nohup ~/nsd/out/$1/net_server > ns.txt 2>&1 < /dev/null &
sleep 10; [ -n "$LATE" ] && { echo "$LATE" > air; }; sleep ${4:-22}
echo "  running: $(ps | grep '/net_server' | grep -v grep | awk '{print $1}'), log lines: scan $(grep -c 'SIM scan' ns.txt)"
if [ -z "$REAL" ]; then sed 's/^/  RESULT /' joins.txt; [ -s joins.txt ] || echo "  RESULT no join request"
else ps -a | grep -i 'w>\|supplicant' | grep -i 'wpa\|wireless\|join\|connect' | sed 's/^/  REAL /'; fi
grep -i 'join' ns.txt | sort | uniq -c | sed 's/^/  log /'
if [ "$2" = noblock ] && [ -z "$REAL" ]; then
echo "  -- fresh real wpa_supplicant, later, $1"
p=$(pid fakewpa); [ -n "$p" ] && kill $p; p=$(pid wpa_supplicant); [ -n "$p" ] && kill $p; sleep 1
echo "  before: supplicant [$(pid wpa_supplicant)], dialogs $(ps -a | grep -c 'w>Connect to')"
REAL=1 bash ~/nsd/sn.sh $1 later $D
echo "  after: supplicant [$(pid wpa_supplicant)], dialogs $(ps -a | grep -c 'w>Connect to')"
fi
