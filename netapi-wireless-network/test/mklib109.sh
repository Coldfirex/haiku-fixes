#!/bin/bash
# Build stock and fixed libbnetapi.so for gcc2 and x86 on VM 109, using the
# upstream/main private headers saved by the libnetapi audit.
C=~/nltest32/build32/common
G=~/t15585/gatesrc/generated/objects/haiku
for arch in ${ARCHS:-gcc2 x86}; do
	P=""; ca=x86_gcc2; [ $arch = x86 ] && { P="setarch x86"; ca=x86; }
	for v in stock fixed; do
		d=~/wln/b-$arch/$v; rm -rf $d; mkdir -p $d; cd $d || exit 1
		tar xf ~/wln/$v.tar --strip-components=1; find . -type f -name "*.[ch]*" -exec sed -i "s/\r$//" {} +; mkdir -p obj
		INC="-Iheaders/os/net -Iheaders/os/add-ons/network_settings -Isrc/kits/network/libnetapi"
		for p in app net shared storage support locale system system/arch/x86; do INC="$INC -I$C/headers/private/$p"; done
		INC="$INC -I$C/src/libs/compat/freebsd_network -I$C/src/libs/compat/freebsd_wlan -idirafter $C/headers/private"
		for f in src/kits/network/libnetapi/*.cpp; do
			$P g++ -c -O2 -fPIC -Wno-multichar -DOPENSSL_ENABLED -DOPENSSL_API_COMPAT=10101 -DOPENSSL_NO_DEPRECATED=1 \
				$INC $f -o obj/$(basename $f .cpp).o > obj/err 2>&1 || { echo "$arch $v FAILED $f"; grep -i error obj/err | head -5; }
		done
		$P g++ -shared -Wl,-soname=libbnetapi.so -o libbnetapi.so obj/*.o $G/$ca/release/kits/shared/libshared.a \
			-lbe -lnetwork -lssl -lcrypto 2>&1 | head -5
		ls -l libbnetapi.so | awk -v a=$arch -v v=$v '{print a, v, $5}'
		nm -D --defined-only libbnetapi.so | awk '{print $3}' | sort > ../$v.syms
	done
	echo "$arch stock/fixed symbol diff: $(diff ~/wln/b-$arch/stock.syms ~/wln/b-$arch/fixed.syms | wc -l)"
done
