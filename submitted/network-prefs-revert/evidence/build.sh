cd ~/npd || exit 1; mkdir -p obj; rm -rf obj/* out; mkdir -p out/old/add-ons out/new/add-ons
fail() { echo "FAILED $1"; grep -m15 -i "error\|:[0-9]*:\|undefined" obj/err; exit 1; }
for v in old new; do
S=$PWD/$v/src; H=$PWD/$v/headers; rm -f obj/*.o
I="-I$S/preferences/network -I$S/libs/compat -I$S/apps/networkstatus -I$S/bin/network/ifconfig -I$H/os/add-ons/network_settings -I$S/libs/compat/freebsd_wlan -I$S/libs/compat/freebsd_network/compat"
for d in app net shared storage interface support system libroot; do I="$I -I$H/private/$d"; done; I="$I -I$H/private"
FL="-O2 -g -Wall -Wno-multichar -fno-strict-aliasing"
for f in $S/preferences/network/*.cpp $S/apps/networkstatus/RadioView.cpp $S/apps/networkstatus/WirelessNetworkMenuItem.cpp $S/bin/network/ifconfig/MediaTypes.cpp; do
g++ -c $FL $I $f -o obj/$(basename $f .cpp).o 2> obj/err || fail "$v $f"; grep -i "warning" obj/err | grep "ServiceV\|NetworkWin"; done
L="-lbe -lbnetapi -lnetwork -llocalestub -lshared"
g++ -Wl,-E -Wl,-soname,_APP_ -o out/$v/Network obj/*.o $L 2> obj/err || fail "link $v"
(cd $S/preferences/network && rc -o ~/npd/obj/a.rsrc Network.rdef && rc -o ~/npd/obj/b.rsrc InterfaceIcons.rdef) && xres -o out/$v/Network obj/a.rsrc obj/b.rsrc && mimeset -f out/$v/Network || fail rsrc
g++ -O1 -g -Wno-multichar $I -c svctest.cpp -o obj/svctest.o 2> obj/err || fail "svctest $v"
g++ -Wl,-E -Wl,-soname,_APP_ -o out/$v/svctest $(ls obj/*.o | grep -v '/Network\.o') $L 2> obj/err || fail "link svctest $v"
g++ $FL $I -I$H/private/kernel -c nouser.cpp -o obj/nouser.o 2> obj/err || fail "nouser $v"
g++ -Wl,-E -Wl,-soname,_APP_ -o out/$v/svcfail $(ls obj/*.o | grep -v "/Network\.o") $L 2> obj/err || fail "link svcfail $v"; xres -o out/$v/svcfail obj/a.rsrc obj/b.rsrc && mimeset -f out/$v/svcfail
xres -o out/$v/svctest obj/a.rsrc obj/b.rsrc && mimeset -f out/$v/svctest || fail "svctest rsrc"
for x in ftpd:FTPService sshd:SSHService telnetd:TelnetService hostname:Hostname; do d=${x%:*}; n=${x#*:}
g++ -shared -fPIC $FL $I $S/add-ons/network_settings/$d/*.cpp -o out/$v/add-ons/$n out/$v/Network $L 2> obj/err || fail "add-on $v $n"; grep -i warning obj/err
(cd $S/add-ons/network_settings/$d && rc -o ~/npd/obj/c.rsrc $n.rdef) && xres -o out/$v/add-ons/$n obj/c.rsrc || fail "rsrc $n"; done
done
echo "Enable returns/GetDefaults in: old $(nm -C out/old/Network | grep -c 'ServiceView::GetDefaults') new $(nm -C out/new/Network | grep -c 'ServiceView::GetDefaults')"
md5sum out/*/Network out/*/svctest out/*/add-ons/*; echo BUILD OK
