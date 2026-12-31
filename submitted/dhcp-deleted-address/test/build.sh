cd ~/dfx || exit 1; mkdir -p obj; S=$PWD/src; H=$PWD/headers
fail() { echo "FAILED $1"; grep -m15 -i "error\|undefined" obj/err; exit 1; }
for v in old new; do rm -f obj/*.o; N=$PWD/nets/$v; mkdir -p out/$v
I="-I$N -I$S/libs/compat -I$S/libs/compat/freebsd_wlan -I$S/libs/compat/freebsd_network/compat -I$H/os/add-ons/network_settings"
for d in app net shared storage kernel support system interface libroot; do I="$I -I$H/private/$d"; done; I="$I -I$H/private"
for f in NetServer AutoconfigClient AutoconfigLooper DHCPClient DHCPv6Client IPv6Dad SLAACClient Services; do
g++ -c -O2 -g -Wall -Wno-multichar -fno-strict-aliasing $I $N/$f.cpp -o obj/$f.o 2> obj/err || fail "$v $f"; [ $f = NetServer ] && grep warning obj/err; done
(cd $N && rc -o ~/dfx/obj/a.rsrc net_server.rdef) || fail rsrc
g++ -o out/$v/net_server obj/*.o -lbe -lnetwork -lbnetapi -lshared 2> obj/err || fail "link $v"
xres -o out/$v/net_server obj/a.rsrc && mimeset -f out/$v/net_server || fail rsrc
echo "$v: text $(grep -c "Could not add an empty address" out/$v/net_server)"; done
md5sum out/*/net_server; echo BUILD OK
