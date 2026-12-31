cd ~/iwt || exit 1; G=/boot/system/settings/network; D=/dev/net/iaxwifi200/0; N=TESTNET; SVC=x-vnd.Haiku-net_server
pid() { ps | grep "/$1 " | grep -v grep | awk '{for(i=2;i<=NF;i++) if ($i ~ /^[0-9]+$/) {print $i; exit}}'; }
addr() { ifconfig $D | grep 'inet addr: [0-9]' | head -1 | sed 's/,.*//; s/.*inet addr: //'; }
ssid() { ifconfig $D | grep 'Network:' | sed 's/^[[:space:]]*//'; }
stopall() { launch_roster stop $SVC > /dev/null 2>&1; for i in 1 2 3 4 5 6; do p=$(pid net_server); [ -z "$p" ] && break; [ $i -gt 3 ] && kill $p; sleep 1; done
 p=$(pid wpa_supplicant); [ -n "$p" ] && kill $p; sleep 2; p=$(pid wpa_supplicant); [ -n "$p" ] && kill -9 $p; ifconfig $D down; sleep 5
 echo "  before: net_server [$(pid net_server)] wpa_supplicant [$(pid wpa_supplicant)] address [$(addr)] $(ssid)"; }
dialog() { ps -a > psa; grep -c 'w>Connect to a WiFi' psa; }
fw() { cat /var/log/syslog.1 /var/log/syslog 2>/dev/null | grep -ac "could not load firmware"; }
ack() { cat /var/log/syslog.1 /var/log/syslog 2>/dev/null | grep -ac "iaxwifi.*Received DHCP_ACK"; }
restore() { cp orig/interfaces $G/interfaces; cp orig/wireless_networks $G/wireless_networks; cmp orig/interfaces $G/interfaces && cmp orig/wireless_networks $G/wireless_networks && echo "settings restored"; }
fwt() { cat /var/log/syslog.1 /var/log/syslog 2>/dev/null | grep -ac "$1"; }
run() { n=$((n + 1)); echo "## $n $(date +%T)"; stopall; f=$(fw); k=$(ack); r=$(fwt 'FWT retry .: 0'); cp t1 $G/interfaces; cp t2 $G/wireless_networks
 nohup /boot/system/servers/net_server > log-$n 2>&1 < /dev/null & s=$(date +%s); while [ $(($(date +%s) - s)) -lt 30 ]; do [ -n "$(ssid)" ] && [ $(ack) -gt $k ] && break; sleep 1; done
 t=$(($(date +%s) - s)); sleep 2; [ -n "$(addr)" ] && a=yes || a=no; echo "  RESULT after $t s: address $a, firmware failures $(($(fw) - f)), retries that worked $(($(fwt 'FWT retry .: 0') - r))"; }
mkdir -p orig; [ -f orig/interfaces ] || cp -p $G/interfaces $G/wireless_networks orig/; rm -f finished
nohup bash -c 'for i in $(seq 1 420); do sleep 10; [ -f ~/iwt/finished ] && exit; done; cp ~/iwt/orig/interfaces ~/iwt/orig/wireless_networks /boot/system/settings/network/; echo "WATCHDOG RESTART" >> ~/iwt/result.txt; rm -f ~/iwt/ok; sync; shutdown -r' > /dev/null 2>&1 < /dev/null &
printf 'interface %s {\n\taddress inet {\n\t\tauto_config true\n\t}\n\tnetwork %s\n}\n' $D $N > t1
printf 'network %s-IoT\nnetwork %s {\n\tauthentication wpa2\n}\n' $N $N > t2
echo "start $(date)"; b=$(date +%s); for i in $(seq 1 ${1:-60}); do [ $(($(date +%s) - b)) -gt 3000 ] && break; run; done
echo "## restore"; stopall; restore; launch_roster start $SVC; for i in $(seq 1 75); do [ -n "$(addr)" ] && break; sleep 1; done; sleep 5
[ -n "$(addr)" ] || { echo "RESTART NEEDED"; touch finished; rm -f ok; sync; shutdown -r; exit; }
touch finished; echo "WIFI DONE"
