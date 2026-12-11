#!/bin/bash
# Build libbnetapi.so from the exported stock and fixed sources on VM 108,
# the same way for both, without touching the shared build tree (its
# headers are only read). Then compare exported symbols with the installed
# library.
H=~/t15585/allsrc
SHARED=$H/generated/objects/haiku/x86_64/release/kits/shared/libshared.a
for v in stock fixed; do
	cd ~/nltest/build/$v || exit 1
	mkdir -p lib obj
	INC="-Iheaders/os/net -Iheaders/os/add-ons/network_settings -Isrc/kits/network/libnetapi"
	for p in app net shared storage support locale system system/arch/x86_64; do
		INC="$INC -I$H/headers/private/$p"
	done
	INC="$INC -I$H/src/libs/compat/freebsd_network -I$H/src/libs/compat/freebsd_wlan -idirafter $H/headers/private"
	fail=0
	for f in src/kits/network/libnetapi/*.cpp; do
		o=obj/$(basename $f .cpp).o
		g++ -c -O2 -fPIC -Wno-multichar -DOPENSSL_ENABLED -DOPENSSL_API_COMPAT=10101 \
			-DOPENSSL_NO_DEPRECATED=1 $INC $f -o $o 2> obj/$(basename $f .cpp).err \
			|| { echo "$v: compile FAILED $f"; head -5 obj/$(basename $f .cpp).err; fail=1; }
	done
	[ $fail = 0 ] || continue
	g++ -shared -Wl,-soname=libbnetapi.so -o lib/libbnetapi.so obj/*.o $SHARED \
		-lbe -lnetwork -lssl -lcrypto 2>&1 | head -5
	ls -la lib/libbnetapi.so
done
cd ~/nltest/build
syms() { nm -D --defined-only "$1" | awk '{print $3}' | sort; }
syms /boot/system/lib/libbnetapi.so > installed.syms
syms stock/lib/libbnetapi.so > stock.syms
syms fixed/lib/libbnetapi.so > fixed.syms
echo "exported symbols: installed $(wc -l < installed.syms), stock-built $(wc -l < stock.syms), fixed-built $(wc -l < fixed.syms)"
echo "--- installed vs stock-built:"; diff installed.syms stock.syms | head
echo "--- stock-built vs fixed-built:"; diff stock.syms fixed.syms | head
