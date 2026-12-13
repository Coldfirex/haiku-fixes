#!/bin/bash
# Build the in-tree libnetservices CookieTest (src/tests/kits/net/service)
# by hand: libcppunit.so and UnitTester from ~/ska/utmain, an add-on with
# only CookieTest (ckaddon.cpp), linked with libnetservices built from
# ~/ska/src. Needs ~/ska/cktest/CookieTest.{cpp,h} and ~/ska/ckaddon.cpp.
# Usage: [CT=<test dir>] build-ck.sh gcc2|x86|x86_64 <name> [fix dir name]
#   test dir: holds CookieTest.{cpp,h} (default ~/ska/cktest).
#   fix dir: ~/ska/<fix>/*.cpp replace the libnetservices sources.
# Output: ~/ska/ck-<arch>-<name>; run with run-ck.sh <arch> <name>.
arch=$1; name=$2; fix=$3
T=~/ska/utmain; L=~/ska/src
CT=${CT:-~/ska/cktest}
case $arch in
	x86) run="setarch x86"; std="-std=gnu++17" ;;
	gcc2) run=""; std="" ;;
	*) run=""; std="-std=gnu++17" ;;
esac
out=~/ska/ck-$arch-$name; rm -rf $out
mkdir -p $out/obj/cppunit $out/obj/ns $out/obj/test $out/lib
CXX="$run g++ $std -O1 -g -fPIC -Wno-multichar"
P=$T/headers/private
INC="-I$L/src/kits/network/libnetservices -I$T/headers -I$T/headers/tools/cppunit -I$P/netservices -I$P/net -I$P"
for p in shared support app storage kernel system; do INC="$INC -I$P/$p"; done
# A private header in the fix dir (e.g. UrlContext.h) wins over the tree's.
[ -n "$fix" ] && INC="-I$HOME/ska/$fix $INC"
fail=0
cc() {	# cc <object dir> <source> [flags] [object name prefix]
	local o=$1/$4$(basename $2 .cpp).o
	$CXX -c $3 $INC $2 -o $o > $o.err 2>&1 \
		|| { echo "$arch: compile FAILED $2"; grep -i error $o.err | head -5; fail=1; }
}
for f in $T/src/tools/cppunit/*.cpp; do
	cc $out/obj/cppunit $f "-DBUILDING_CPPUNIT -DNO_ELF_SYMBOL_PATCHING"
done
# cppunit/TestAssert.cpp has the same name as ../TestAssert.cpp (which
# defines DecodeResult): give these objects a prefix so neither is lost.
for f in $T/src/tools/cppunit/cppunit/*.cpp; do
	cc $out/obj/cppunit $f "-DBUILDING_CPPUNIT -DNO_ELF_SYMBOL_PATCHING" cu-
done
for f in $L/src/kits/network/libnetservices/*.cpp; do
	b=$(basename $f)
	[ -n "$fix" ] && [ -f ~/ska/$fix/$b ] && { f=~/ska/$fix/$b; echo "$arch: using $f"; }
	cc $out/obj/ns $f "-DOPENSSL_ENABLED"
done
cc $out/obj/test $CT/CookieTest.cpp
cc $out/obj/test ~/ska/ckaddon.cpp "-I$CT"
# libshared.a is not built -fPIC, so its HashString goes into the add-on.
cc $out/obj/test ~/ska/ckshared/HashString.cpp
cc $out/obj $T/src/tests/UnitTester.cpp "-I$T/src/tests"
[ $fail = 0 ] || exit 1
$CXX -shared -o $out/libcppunit.so $out/obj/cppunit/*.o -lbe 2>&1 | head
$CXX -o $out/UnitTester $out/obj/UnitTester.o -L$out -lcppunit -lbe 2>&1 | head
# Geolocation.o is left out: it needs BJson (libshared), and the cookie tests
# do not use it; -z,defs would refuse the undefined reference.
$CXX -shared -o $out/lib/servicekitcookietest.so $out/obj/test/*.o \
	-Wl,-z,defs $(ls $out/obj/ns/*.o | grep -v /Geolocation.o) -L$out -lcppunit -lbe -lbnetapi -lnetwork -lcrypto -lssl -lz \
	2>&1 | head
ls -l $out/UnitTester $out/libcppunit.so $out/lib/servicekitcookietest.so \
	2>/dev/null | awk '{print "built", $NF}'
