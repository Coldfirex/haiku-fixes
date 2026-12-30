cd ~/npd; F=/boot/system/settings/network/resolv.conf; U=~/config/non-packaged/add-ons/"Network Settings"
ls -la /boot/system/settings/network; cat /boot/system/settings/network/services 2>/dev/null
mkdir -p shots "$U"
for v in stock old new; do rm -f "$U/DNSClientService"; [ $v = stock ] || cp out/DNSClientService-$v "$U/DNSClientService"
printf '# Static DNS Only\nnameserver 192.0.2.1\nnameserver 192.0.2.2\nsearch a.example b.example\n' > $F
/boot/system/preferences/Network > app-$v.log 2>&1 & sleep 5
t=$(ps | awk '/preferences\/Network/{print $(NF-3); exit}'); echo "## $v team $t"; listimage $t | grep 'DNSClient' | sed 's/  */ /g'
for i in 7 8 9 10 11 12; do hey Network set Selection $i of View list of Window 0 to true > /dev/null 2>&1; sleep 1; screenshot -s ~/npd/shots/$v-$i.png; done
hey Network quit > /dev/null 2>&1; sleep 3; echo "still running: $(ps | grep -c 'preferences/[N]etwork')"; sort app-$v.log | uniq -c; done
echo APP END
