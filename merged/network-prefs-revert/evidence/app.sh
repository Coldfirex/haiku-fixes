cd ~/npd; mkdir -p shots; D=/boot/system/settings/network; F=$D/services; cp $F orig; cp $D/hostname orighost
echo "services at the start:"; cat $F; ls -l $(finddir B_SYSTEM_SETTINGS_DIRECTORY)/network
echo "######## does a connection start the server?"
try() { printf "$1" > $F; cat orig >> $F; sleep 4; ~/npd/out/old/svctest try $2; }
ls -l /boot/system/bin/ftpd /boot/system/bin/telnetd
for l in ftpd /boot/system/bin/ftpd; do echo "  launch $l"; try "service ftp {\n\tlaunch\t$l\n\tport\t2121\n}\n" 2121; done
for l in telnetd /boot/system/bin/telnetd; do echo "  launch $l"; try "service telnet {\n\tlaunch\t$l\n\tport\t2323\n}\n" 2323 12; done
cp orig $F; sleep 3; tail -300 /var/log/syslog | grep -i "Could not start\|Launch service" | tail -8
NP=/boot/home/config/non-packaged/add-ons/"Network Settings"; mkdir -p "$NP"
for v in ${VERS:-old new}; do cp out/$v/add-ons/* "$NP"/; for m in ${MODES:-nouser ""}; do echo "######## $v $m"; timeout 200 out/$v/$([ "$m" = nouser ] && echo svcfail || echo svctest) $m > t-$v$m.txt 2>&1 & p=$!; sleep 6
wait $p; echo "exit $?" >> t-$v$m.txt; cat t-$v$m.txt; if [ "$m" = nouser ]; then useradd -d /boot/home -s /bin/sh sshd; echo "sshd user back: $(grep -c ^sshd: /etc/passwd)"; echo "# none" > $F; sleep 5; fi; cp orig $F 2>/dev/null; cp orighost $D/hostname; sleep 4; done
out/$v/Network > app-$v.log 2>&1 & sleep 7; hey Network set Selection 10 of View list of Window 0 to true > /dev/null 2>&1; sleep 2; screenshot -s ~/npd/shots/$v.png; hey Network quit > /dev/null 2>&1; sleep 2; done
rm -f "$NP"/*; ls ~/Desktop/*debug* 2>/dev/null; echo "APP END"
