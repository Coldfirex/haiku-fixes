# wifi.sh: runs on its own on the laptop. Each case replaces the running net_server and the settings; the end restores both.
cd ~/nsw || exit 1; G=/boot/system/settings/network; D=/dev/net/iaxwifi200/0; N=HOMENET; SVC=x-vnd.Haiku-net_server
pid() { ps | grep "/$1 " | grep -v grep | awk '{for(i=2;i<=NF;i++) if ($i ~ /^[0-9]+$/) {print $i; exit}}'; }
addr() { ifconfig $D | grep 'inet addr: [0-9]' | head -1 | sed 's/,.*//; s/.*inet addr: //'; }
ssid() { ifconfig $D | grep 'Network:' | sed 's/^[[:space:]]*//'; }
stopall() { launch_roster stop $SVC > /dev/null 2>&1; for i in 1 2 3 4 5 6; do p=$(pid net_server); [ -z "$p" ] && break; [ $i -gt 3 ] && kill $p; sleep 1; done
 p=$(pid wpa_supplicant); [ -n "$p" ] && kill $p; sleep 2; p=$(pid wpa_supplicant); [ -n "$p" ] && kill -9 $p; ifconfig $D down; sleep 5
 echo "  before: net_server [$(pid net_server)] wpa_supplicant [$(pid wpa_supplicant)] address [$(addr)] $(ssid)"; }
dialog() { ps -a > psa; grep -c 'w>Connect to a WiFi' psa; }
fw() { cat /var/log/syslog.old /var/log/syslog 2>/dev/null | grep -c "could not load firmware"; }
ack() { cat /var/log/syslog.old /var/log/syslog 2>/dev/null | grep -c "iaxwifi.*Received DHCP_ACK"; }
restore() { cp orig/interfaces $G/interfaces; cp orig/wireless_networks $G/wireless_networks; cmp orig/interfaces $G/interfaces && cmp orig/wireless_networks $G/wireless_networks && echo "settings restored"; }
run() { # version name block saved
 n=$((n + 1)); echo "## $n $2, $1"; stopall; f=$(fw); k=$(ack); { printf 'interface %s {\n\taddress inet {\n\t\tauto_config true\n\t}\n%s}\n' $D "$3"; } > t1; printf '%s' "$4" > t2; cp t1 $G/interfaces; cp t2 $G/wireless_networks
 nohup ~/nsw/out/$1/net_server > log-$n-$2-$1 2>&1 < /dev/null & s=$(date +%s); while [ $(($(date +%s) - s)) -lt 30 ]; do [ -n "$(ssid)" ] && [ $(ack) -gt $k ] && break; sleep 1; done
 t=$(($(date +%s) - s)); sleep 2; echo "  RESULT $2 $1 after $t s: address [$(addr)] $(ssid); dialogs $(dialog); DHCP answers $(($(ack) - k)); firmware failures $(($(fw) - f)); running $(ps | grep '/net_server ' | grep -v grep | awk '{print $1}')"
 echo "  request $(sed -n "/REQUEST has/,/REQUEST END/p" log-$n-$2-$1 | grep -v "^BMessage" | md5sum | cut -c1-12), sent $(grep -c "REQUEST END" log-$n-$2-$1)"; }
mkdir -p orig; [ -f orig/interfaces ] || cp -p $G/interfaces $G/wireless_networks orig/; rm -f finished
# If this script hangs or dies: settings back and restart, which starts the packaged net_server.
nohup bash -c 'for i in $(seq 1 270); do sleep 10; [ -f ~/nsw/finished ] && exit; done; cp ~/nsw/orig/interfaces ~/nsw/orig/wireless_networks /boot/system/settings/network/; echo "WATCHDOG RESTART" >> ~/nsw/result.txt; sync; shutdown -r' > /dev/null 2>&1 < /dev/null &
W2="network $N {
	authentication wpa2
}
"
IOT="network $N-IoT
"
M=$(cat mac)
listed="	network $N
"
echo "start $(date)"
for v in $(for i in 1 2 3 4 5 6 7 8; do echo old new new old; done); do run $v listed "$listed" "$IOT$W2"; done
echo "## restore"; stopall; restore; launch_roster start $SVC; for i in $(seq 1 75); do [ -n "$(addr)" ] && break; sleep 1; done; sleep 5
echo "  END address [$(addr)] $(ssid); net_server $(ps | grep '/net_server ' | grep -v grep | awk '{print $1}')"
case "$(ps | grep '/net_server ' | grep -v grep)" in /boot/system/servers/*) ok=1;; *) ok=;; esac
[ -n "$ok" ] && [ -n "$(addr)" ] || { echo "RESTART NEEDED"; touch finished; sync; shutdown -r; exit; }
touch finished; echo "WIFI DONE"
