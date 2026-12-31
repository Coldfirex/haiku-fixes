cd ~/nsd || exit 1; mkdir -p obj; S=$PWD/src; H=$PWD/headers
fail() { echo "FAILED $1"; grep -m15 -i "error\|undefined" obj/err; exit 1; }
g++ -O2 -Wall -Wno-multichar fakewpa.cpp -o fakewpa -lbe -lnetwork -lbnetapi 2> obj/err || fail fakewpa
for v in first new; do rm -f obj/*.o; N=$PWD/nets/$v; mkdir -p out/$v
I="-I$N -I$S/libs/compat -I$S/libs/compat/freebsd_wlan -I$S/libs/compat/freebsd_network/compat -I$H/os/add-ons/network_settings"
for d in app net shared storage kernel support system interface libroot; do I="$I -I$H/private/$d"; done; I="$I -I$H/private"
for f in NetServer AutoconfigClient AutoconfigLooper DHCPClient DHCPv6Client IPv6Dad SLAACClient Services; do
g++ -c -O2 -g -Wall -Wno-multichar -fno-strict-aliasing $I $N/$f.cpp -o obj/$f.o 2> obj/err || fail "$v $f"; [ $f = NetServer ] && grep warning obj/err; done
g++ -c -O2 -g -Wall -Wno-multichar $I simwlan.cpp -o obj/simwlan.o 2> obj/err || fail simwlan
(cd $N && rc -o ~/nsd/obj/a.rsrc net_server.rdef) || fail rsrc
g++ -o out/$v/net_server obj/*.o -lbe -lnetwork -lbnetapi -lshared 2> obj/err || fail "link $v"
xres -o out/$v/net_server obj/a.rsrc && mimeset -f out/$v/net_server || fail rsrc
echo "$v: _GetAutoJoinNetworks $(nm -C out/$v/net_server | grep -c _GetAutoJoinNetworks), simulated IsWireless $(nm -C out/$v/net_server | grep -c ' T BNetworkDevice::IsWireless')"; done
md5sum out/*/net_server; echo BUILD OK
