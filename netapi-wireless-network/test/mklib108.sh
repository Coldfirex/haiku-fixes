#!/bin/bash
# Build stock and fixed libbnetapi.so in ~/wln/build on VM 108 (headers of
# the shared tree are only read).
H=~/t15585/allsrc
SHARED=$H/generated/objects/haiku/x86_64/release/kits/shared/libshared.a
mkdir -p ~/wln/build; cd ~/wln/build || exit 1
for v in stock fixed; do
	rm -rf $v; tar xf ~/wln/$v.tar
	cd $v; mkdir -p obj
	INC="-Iheaders/os/net -Iheaders/os/add-ons/network_settings -Isrc/kits/network/libnetapi"
	for p in app net shared storage support locale system system/arch/x86_64; do INC="$INC -I$H/headers/private/$p"; done
	INC="$INC -I$H/src/libs/compat/freebsd_network -I$H/src/libs/compat/freebsd_wlan -idirafter $H/headers/private"
	for f in src/kits/network/libnetapi/*.cpp; do
		g++ -c -O2 -fPIC -Wno-multichar -DOPENSSL_ENABLED -DOPENSSL_API_COMPAT=10101 -DOPENSSL_NO_DEPRECATED=1 \
			$INC $f -o obj/$(basename $f .cpp).o 2>obj/err || { echo "$v FAILED $f"; head -5 obj/err; }
	done
	g++ -shared -Wl,-soname=libbnetapi.so -o libbnetapi.so obj/*.o $SHARED -lbe -lnetwork -lssl -lcrypto 2>&1 | head -5
	ls -l libbnetapi.so | awk -v v=$v '{print v, $5}'
	cd ..
done
nm -D --defined-only stock/libbnetapi.so | awk '{print $3}' | sort > s.syms
nm -D --defined-only fixed/libbnetapi.so | awk '{print $3}' | sort > f.syms
nm -D --defined-only /boot/system/lib/libbnetapi.so | awk '{print $3}' | sort > i.syms
echo "symbols: installed $(wc -l < i.syms) stock $(wc -l < s.syms) fixed $(wc -l < f.syms); stock/fixed diff: $(diff s.syms f.syms | wc -l); installed/stock diff: $(diff i.syms s.syms | wc -l)"
