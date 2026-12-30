cd ~/npd || exit 1; mkdir -p out obj; rm -f out/* obj/*
FL="-O2 -Wall -Wno-multichar -fno-strict-aliasing"
fail() { echo "FAILED $1"; grep -m15 -i "error\|:[0-9]*:\|undefined" obj/err; exit 1; }
for v in old new; do
S=$PWD/$v/src; H=$PWD/$v/headers
I="-I$S/preferences/network -I$S/servers/net -I$S/libs/compat -I$S/libs/compat/freebsd_wlan -I$H/os/add-ons/network_settings"
for d in app net shared storage; do I="$I -I$H/private/$d"; done; I="$I -I$H/private -I$H/private/system -I$H/private/interface -I$H/private/support -I$H/private/libroot"
c() { g++ -c -fPIC $FL $I $1 -o obj/$v-$(basename $1 .cpp).o 2> obj/err || fail "$v $1"; grep -i warning obj/err; }
for f in $S/add-ons/network_settings/dnsclient/*.cpp $S/preferences/network/IPAddressControl.cpp $S/preferences/network/NetworkSettingsAddOn.cpp $PWD/dnstest.cpp; do c $f; done
A="obj/$v-DNS*.o"; [ $v = new ] && A="$A obj/$v-ResolverFile.o"
g++ -o out/dnstest-$v obj/$v-dnstest.o $A obj/$v-IPAddressControl.o obj/$v-NetworkSettingsAddOn.o -lbe -lbnetapi -lnetwork -llocalestub -lshared 2> obj/err || fail "link dnstest $v"
g++ -shared -o out/DNSClientService-$v $A /boot/system/preferences/Network -lbe -lbnetapi -lnetwork -llocalestub -lshared 2> obj/err || fail "link add-on $v"
rc -o obj/a.rsrc $S/add-ons/network_settings/dnsclient/DNSClientService.rdef && xres -o out/DNSClientService-$v obj/a.rsrc && mimeset -f out/DNSClientService-$v || fail "rsrc"
for f in NetServer AutoconfigClient AutoconfigLooper DHCPClient DHCPv6Client IPv6Dad SLAACClient Services; do [ -f $S/servers/net/$f.cpp ] && c $S/servers/net/$f.cpp; done
g++ -o out/net_server-$v $(ls obj/$v-*.o | grep -v 'DNS\|dnstest\|Resolver\|IPAddr\|NetworkSett') -lshared -lbe -lnetwork -lbnetapi 2> obj/err || fail "link net_server $v"
rc -o obj/r.rsrc $S/servers/net/net_server.rdef && xres -o out/net_server-$v obj/r.rsrc && mimeset -f out/net_server-$v || fail "rsrc net_server"
done
nm -C out/dnstest-new | grep -c ResolverFile; nm -C out/dnstest-old | grep -c ResolverFile; md5sum out/*; echo BUILD OK
