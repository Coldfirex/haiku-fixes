cd ~/npd; mkdir -p shots; F=/boot/system/settings/network/interfaces; cp $F orig 2>/dev/null
echo "interfaces file at the start: $(ls -l $F 2>&1 | tail -c 60)"
NP=/boot/home/config/non-packaged/add-ons/"Network Settings"; mkdir -p "$NP"
for v in old new; do cp out/$v/add-ons/* "$NP"/; echo "######## $v"; timeout 400 out/$v/revtest 2>&1; echo "exit $?"; done
rm -f "$NP"/IPv?Interface; [ -f orig ] && cp orig $F || rm -f $F
ls ~/Desktop/*debug* 2>/dev/null; echo "APP END"
