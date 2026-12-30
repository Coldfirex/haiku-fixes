cd ~/npd || exit 1; mkdir -p out/old out/new obj; rm -rf obj/*
fail() { echo "FAILED $1"; grep -m15 -i "error\|:[0-9]*:\|undefined" obj/err; exit 1; }
for v in old new; do
S=$PWD/$v/src; H=$PWD/$v/headers; rm -f obj/*.o
I="-I$S/preferences/network -I$S/libs/compat -I$S/apps/networkstatus -I$S/bin/network/ifconfig -I$H/os/add-ons/network_settings -I$S/libs/compat/freebsd_wlan -I$S/libs/compat/freebsd_network/compat"
for d in app net shared storage interface support system libroot; do I="$I -I$H/private/$d"; done; I="$I -I$H/private"
for f in $S/preferences/network/*.cpp $S/apps/networkstatus/RadioView.cpp $S/apps/networkstatus/WirelessNetworkMenuItem.cpp $S/bin/network/ifconfig/MediaTypes.cpp; do
g++ -c -O2 -g -Wall -Wno-multichar -fno-strict-aliasing $I $f -o obj/$(basename $f .cpp).o 2> obj/err || fail "$v $f"; grep -i "warning" obj/err | grep "InterfaceAddress\|IPAddressC"; done
g++ -Wl,-E -Wl,-soname,_APP_ -o out/$v/Network obj/*.o -lbe -lbnetapi -lnetwork -llocalestub -lshared 2> obj/err || fail "link $v"
(cd $S/preferences/network && rc -o ~/npd/obj/a.rsrc Network.rdef && rc -o ~/npd/obj/b.rsrc InterfaceIcons.rdef) && xres -o out/$v/Network obj/a.rsrc obj/b.rsrc && mimeset -f out/$v/Network || fail rsrc
for n in 4 6; do mkdir -p out/$v/add-ons; g++ -shared -fPIC -O2 -g -Wno-multichar $I $S/add-ons/network_settings/ipv$n/IPv${n}InterfaceAddOn.cpp -o out/$v/add-ons/IPv${n}Interface out/$v/Network -lbe -lbnetapi -llocalestub -lshared 2> obj/err || fail "add-on $v $n"; (cd $S/add-ons/network_settings/ipv$n && rc -o ~/npd/obj/c.rsrc IPv${n}Interface.rdef) && xres -o out/$v/add-ons/IPv${n}Interface obj/c.rsrc; done
g++ -O1 -g -Wno-multichar $I ~/npd/iftest.cpp $S/preferences/network/InterfaceAddressView.cpp $S/preferences/network/IPAddressControl.cpp -o out/$v/iftest -lbe -lbnetapi -lnetwork -llocalestub -lshared 2> obj/err || fail "iftest $v"
done
md5sum out/*/Network out/*/iftest out/*/add-ons/*; echo BUILD OK
