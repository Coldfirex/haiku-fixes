cd ~/npd; mkdir -p shots; F=/boot/system/settings/network/interfaces; cp $F orig 2>/dev/null; IF=/dev/net/ipro1000/0
echo "interfaces file at the start: $(ls -l $F 2>&1 | tail -c 60)"
for v in old new; do echo "######## $v"; timeout 330 out/$v/iftest 2>&1; echo "exit $?"; done
echo "######## real application, IPv6 disabled in the settings"
printf 'interface %s {\n\taddress inet {\n\t\tauto_config\ttrue\n\t}\n\taddress inet6 {\n\t\tauto_config\tfalse\n\t}\n}\n' $IF > $F; sleep 10; ifconfig $IF | grep inet
NP=/boot/home/config/non-packaged/add-ons/"Network Settings"; mkdir -p "$NP"
for v in old new; do cp out/$v/add-ons/* "$NP"/; out/$v/Network > app-$v.log 2>&1 & p=$!; sleep 8; listimage $(ps | awk "/out.$v.Network/{print \$(NF-3); exit}") | grep -o "/[^ ]*IPv[46]Interface\|/[^ ]* Settings/IPv[46]Interface" | sed "s/^/$v loads /"
for i in 1 2; do hey Network set Selection $i of View list of Window 0 to true > /dev/null 2>&1; sleep 2; screenshot -s ~/npd/shots/$v-$i.png; done
hey Network quit > /dev/null 2>&1; sleep 3; kill $p 2>/dev/null; done
rm -f "$NP"/IPv?Interface
[ -f orig ] && cp orig $F || rm -f $F
ls ~/Desktop/*iftest* ~/Desktop/Network-*-debug* 2>/dev/null | tail -3; echo "APP END"
