cd ~/npd; mkdir -p shots ~/config/settings/system/debug_server
echo 'default_action report' > ~/config/settings/system/debug_server/settings
IF=/dev/net/ipro1000/0; rows() { ifconfig $IF 2>&1 | grep 'inet' | sed 's/^/  /'; }
there() { ! ifconfig $IF 2>&1 | grep -q "not found"; }
addif() { for n in 1 2 3; do ifconfig $IF inet 10.77.0.15 255.255.255.0 up 2>&1; there && { echo "added by ifconfig, try $n"; return; }; sleep 2; done
ls -l /dev/net/ipro1000; ps | grep "[n]et_server"; ns=$(ps | awk "/\/net_server/{print \$(NF-3); exit}"); kill $ns; sleep 8; ps | grep "[n]et_server" || { /system/servers/net_server > /dev/null 2>&1 & sleep 8; }
there && echo "added by net_server restart" || echo "NOT ADDED"; }
crashes() { ls ~/Desktop/Network-*-debug-*.report 2>/dev/null | wc -l; }
for m in debug guard; do for v in old new; do
echo "#### $m $v"; c0=$(crashes); export LD_PRELOAD=libroot_debug.so; [ $m = guard ] && export MALLOC_DEBUG=g || unset MALLOC_DEBUG
out/$v/Network > app-$m-$v.log 2>&1 & p=$!; unset LD_PRELOAD MALLOC_DEBUG
sleep 10; t=$(ps | awk '/out\/'$v'\/Network/{print $(NF-3); exit}'); listimage $t | grep -o '/[^ ]*/Network$\|[^/]*libroot[^ ]*$\|VPNInterface$' | sort -u
screenshot -s ~/npd/shots/$m-$v-1start.png
ifconfig --delete $IF; sleep 4; echo "deleted: $(ifconfig $IF 2>&1 | grep -c inet)"; screenshot -s ~/npd/shots/$m-$v-2gone.png
addif; sleep 6; ifconfig $IF down 2>&1; sleep 2; ifconfig $IF up 2>&1; sleep 3; rows; screenshot -s ~/npd/shots/$m-$v-3back.png
for i in 1 2; do timeout 10 hey Network set Selection $i of View list of Window 0 to true > /dev/null 2>&1; sleep 2; screenshot -s ~/npd/shots/$m-$v-4sel$i.png; done
echo "running before quit: $(ps | grep -c "out/$v/[N]etwork")"
timeout 10 hey Network quit > /dev/null 2>&1; sleep 5; echo "running after quit: $(ps | grep -c "out/$v/[N]etwork"), new crash reports: $(( $(crashes) - c0 ))"; kill $p 2>/dev/null; sleep 1
grep -v 'has no address' app-$m-$v.log | sort | uniq -c | head -15
done; done
for r in ~/Desktop/Network-*-debug-*.report; do [ -f "$r" ] && { echo "== $r"; grep -A25 "Exception\|Debugger call\|Active Threads" "$r" | head -60; }; done
echo APP END
