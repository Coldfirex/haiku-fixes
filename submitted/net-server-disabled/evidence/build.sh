cd ~/nsd || exit 1; mkdir -p obj out/old out/new
fail() { echo "FAILED $1"; grep -m15 -i "error\|undefined" obj/err; exit 1; }
for v in old new; do rm -f obj/*; S=$PWD/$v/src; H=$PWD/$v/headers
I="-I$S/servers/net -I$S/libs/compat -I$S/libs/compat/freebsd_wlan -I$S/libs/compat/freebsd_network/compat -I$H/os/add-ons/network_settings"
for d in app net shared storage kernel support system interface libroot; do I="$I -I$H/private/$d"; done; I="$I -I$H/private"
for f in NetServer AutoconfigClient AutoconfigLooper DHCPClient DHCPv6Client IPv6Dad SLAACClient Services; do
g++ -c -O2 -g -Wall -Wno-multichar -fno-strict-aliasing $I $S/servers/net/$f.cpp -o obj/$f.o 2> obj/err || fail "$v $f"; [ $f = NetServer ] && grep warning obj/err; done
g++ -o out/$v/net_server obj/*.o -lbe -lnetwork -lbnetapi -lshared 2> obj/err || fail "link $v"
(cd $S/servers/net && rc -o ~/nsd/obj/a.rsrc net_server.rdef) && xres -o out/$v/net_server obj/a.rsrc && mimeset -f out/$v/net_server || fail rsrc; done
echo "_ConfigureSavedInterface in: old $(nm -C out/old/net_server | grep -c _ConfigureSavedInterface) new $(nm -C out/new/net_server | grep -c _ConfigureSavedInterface)"
for v in prevf newf; do mkdir -p out/$v; mv obj/NetServer.o obj/keep; cp $v.cpp $S/servers/net/Fault.cpp; g++ -c -O2 -g -Wall -Wno-multichar -fno-strict-aliasing $I $S/servers/net/Fault.cpp -o obj/Fault.o 2> obj/err || fail "$v"; g++ -o out/$v/net_server obj/*.o -lbe -lnetwork -lbnetapi -lshared 2> obj/err || fail "link $v"; xres -o out/$v/net_server obj/a.rsrc && mimeset -f out/$v/net_server || fail rsrc; rm obj/Fault.o; mv obj/keep obj/NetServer.o; done
for v in old new prevf newf; do echo "$v: NSFAIL $(strings out/$v/net_server | grep -c NSFAIL)"; done
md5sum out/*/net_server; echo BUILD OK
