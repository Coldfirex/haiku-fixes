export LC_ALL=C
mon() { P "echo '$1' | qm monitor 110 2>&1 | grep -iE 'error|not found' | head -3"; }
S() { T=${T:-90} V "bash ~/nsd/ns.sh $*"; }
ifs() { V 'ifconfig | grep "^/dev/net" | cut -f1 | tr -d " " | sort'; }
rebootvm() { V 'sync; shutdown -r -q'; sleep 15; upw || { echo "NOT ANSWERING, hard reset"; P "qm reset 110"; sleep 15; upw || stop "no boot after reset"; }; sleep 15; }
sendit() { [ "$(V "[ -e ~/$2 ] && echo there || echo free")" = free ] || stop "~/$2 exists already"
 tar cf - -C $1 . | Vin "mkdir ~/$2 && cd ~/$2 && tar xf - && echo copied"
 x=$(cd $1; find . -type f | sort | xargs cat | md5sum | cut -c1-32); y=$(V "cd ~/$2; find . -type f | LC_ALL=C sort | xargs cat | md5sum" | cut -c1-32); [ "$x" = "$y" ] || stop "copy $1"; }
plug() { mon "device_add usb-net,netdev=unp,id=un,bus=tx.0"; sleep 20; echo "  there now: $(ifs | tr "\n" " ")"; }
unplug() { mon "device_del un"; sleep 6; }
restore() { V "cp ~/nsd/orig /boot/system/settings/network/interfaces"; rebootvm; }
fresh() { restore; S use $1 $N; plug; unplug; }
netserver() { a=$1; echo "######## $a"; [ "$(V getarch)" = $a ] || stop arch; V 'uname -v'; sendit d nsd; T=900 V 'cd ~/nsd; bash build.sh 2>&1 | tail -30' | tee b-$a.txt; grep -q "BUILD OK" b-$a.txt || stop build
 N=$(V 'for i in $(ifconfig | grep "^/dev/net" | cut -f1); do ifconfig $i | grep -q "10\.77\.0" && echo $i; done' | head -1); echo "test interface: $N"; [ -n "$N" ] || stop "no test interface"
 V 'cp /boot/system/settings/network/interfaces ~/nsd/orig'
 for v in old new; do echo "#### $v, one missing card, two cards without settings"; restore; plug; U=/dev/net/usb_ecm/0; S set x gone; S use $v $N; S st $N $v-two-card; S st $U $v-two-usb; unplug; done
 for v in prevf newf; do echo "#### $v, lending fails"; fresh $v; U=/dev/net/usb_ecm/1; S set $U static 77; S use $v $N fail; S st $N $v-faillend-card; plug; S st $U $v-faillend-usb; unplug; done
 echo "#### new, lent settings"; fresh new; U=/dev/net/usb_ecm/1; S set $U static 77; S use new $N; S st $N new-borrow-before; plug; S st $N new-borrow-card; S st $U new-borrow-usb; unplug
 U=/dev/net/usb_ecm/2; S set $U static 78; plug; S st $U new-borrow-next; unplug
 echo "#### new, plugged in"; fresh new; K=0
 for c in disabled static none mtuonly badmask; do K=$((K+1)); U=/dev/net/usb_ecm/$K; S set $U $c 78; sleep 3; plug; S st $U new-plug-$c; unplug; done
 echo "#### disabled at the start, then enabled"; restore; S set $N disabled; S use new $N; S st $N new-start-disabled; V "ifconfig $N up"; sleep 15; S st $N new-ifconfig-up; S set $N disabledmissing; sleep 6; S st $N new-saved-again; S set $N static; sleep 6; S st $N new-enabled-in-file
 echo "#### real restarts"; L=/boot/system/settings/launch; V "mkdir -p $L; printf 'service x-vnd.Haiku-net_server {\\n\\tlaunch /boot/home/nsd/out/new/net_server\\n}\\n' > $L/netsrv"
 for c in disabled static; do S set $N $c; rebootvm; V "ps | grep /net_server | grep -v grep | cut -c1-60"; S st $N "new-reboot-$c"; done
 V 'cat ~/nsd/log-*.txt' > log-$a.txt; }
upw || stop "no boot"; netserver x86_64
off || T=200 P "qm stop 110"; P "qm set 110 --boot order=ide1" | tail -1; VK=$HOME/.ssh/known_hosts_vm110; T=200 P 'qm start 110' > /dev/null; upw || stop "no 32-bit boot"; netserver x86_gcc2
echo ALLDONE
