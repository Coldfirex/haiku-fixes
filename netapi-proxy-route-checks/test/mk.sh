#!/bin/bash
# Build libbnetapi.so variants in ~/nl2/b-$ARCH. $1 = gcc2|x86|x86_64.
# "stock" is built in full; other variants copy its objects and recompile
# the sources that differ.
ARCH=$1; cd ~/nl2 || exit 1
case $ARCH in
x86_64) P=""; H=~/t15585/allsrc; SH=$H/generated/objects/haiku/x86_64/release/kits/shared/libshared.a; SYS=system/arch/x86_64 ;;
gcc2) P=""; H=~/nltest32/build32/common; SH=~/t15585/gatesrc/generated/objects/haiku/x86_gcc2/release/kits/shared/libshared.a; SYS=system/arch/x86 ;;
x86) P="setarch x86"; H=~/nltest32/build32/common; SH=~/t15585/gatesrc/generated/objects/haiku/x86/release/kits/shared/libshared.a; SYS=system/arch/x86 ;;
esac
B=~/nl2/b-$ARCH; rm -rf $B; mkdir -p $B
for v in stock cookie abstract scan proxy smbase smsize test; do (cd $B && tar xf ~/nl2/$v.tar); done
cc() { # dir file
	local INC="-I$1/headers/os/net -I$1/headers/os/add-ons/network_settings -I$1/src/kits/network/libnetapi"
	for p in app net shared storage support locale system $SYS; do INC="$INC -I$H/headers/private/$p"; done
	INC="$INC -I$H/src/libs/compat/freebsd_network -I$H/src/libs/compat/freebsd_wlan -idirafter $H/headers/private"
	$P g++ -c -O2 -fPIC -Wno-multichar -DOPENSSL_ENABLED -DOPENSSL_API_COMPAT=10101 -DOPENSSL_NO_DEPRECATED=1 \
		$INC $1/src/kits/network/libnetapi/$2 -o $1/obj/${2%.cpp}.o > $1/obj/${2%.cpp}.err 2>&1 \
		|| { echo "$ARCH $(basename $1) FAILED $2"; grep -v "warning\|note:\|In file\|from " $1/obj/${2%.cpp}.err | head -5; }
}
link() { $P g++ -shared -Wl,-soname=libbnetapi.so -o $1/libbnetapi.so $1/obj/*.o $SH -lbe -lnetwork -lssl -lcrypto 2>&1 | head -3; }
mkdir -p $B/stock/obj
for f in $B/stock/src/kits/network/libnetapi/*.cpp; do cc $B/stock $(basename $f); done
link $B/stock
for v in cookie abstract scan proxy smbase smsize; do
	mkdir -p $B/$v/obj; cp $B/stock/obj/*.o $B/$v/obj/
	changed=""
	for f in $B/$v/src/kits/network/libnetapi/*.cpp; do
		cmp -s $f $B/stock/src/kits/network/libnetapi/$(basename $f) || { changed="$changed $(basename $f)"; cc $B/$v $(basename $f); }
	done
	link $B/$v
	echo "$ARCH $v: recompiled$changed"
done
nm -D --defined-only $B/stock/libbnetapi.so | awk '{print $3}' | sort > $B/stock.syms
for v in cookie abstract scan proxy smbase smsize; do
	nm -D --defined-only $B/$v/libbnetapi.so | awk '{print $3}' | sort > $B/$v.syms
	echo "$ARCH $v: exported symbols vs stock: $(diff $B/stock.syms $B/$v.syms | grep -c '^[<>]') lines differ"
done
