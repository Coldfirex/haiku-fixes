cd ~/npd; NP=/boot/home/config/non-packaged/add-ons/"Network Settings"; mkdir -p "$NP"
n() { ps | grep '/npd/out/.*/Network' | grep -vc grep; }
for v in svc host svc main svc; do cp out/$v/add-ons/* "$NP"/; (out/$v/Network > app-$v.log 2>&1; echo "ended with $?" >> app-$v.log) & 
for i in 1 2 3 4 5 6 7 8 9 10; do sleep 1; [ $(n) -gt 0 ] && break; done; echo "$v: seen after $i s"; sleep 8; echo "  still running: $(n), windows: $(hey Network count Window 2>/dev/null | tr '\n\t' '  ')"
hey Network quit > /dev/null 2>&1; for i in $(seq 1 20); do [ $(n) = 0 ] && break; sleep 1; done; echo "  gone after quit: $i s"; sleep 1; cat app-$v.log | grep -v 'no address specified'; done
ls ~/Desktop/*debug*$(date +%d-%m-%Y)* 2>/dev/null; echo "APP END"
