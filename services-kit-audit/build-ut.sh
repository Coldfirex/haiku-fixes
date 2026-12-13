#!/bin/bash
# Build the libnetservices2 unit tests (src/tests/kits/net/netservices2) by
# hand, without jam: libcppunit.so (src/tools/cppunit), UnitTester, and the
# netservicekit2test.so add-on linked with libnetservices2 built from the
# same tree. The tests start /bin/python3 with resources/kits/service/*.py
# relative to the working directory, so those are copied next to UnitTester.
#
# Usage: build-ut.sh x86|x86_64 <tree>
#   <tree>: ~/ska/<tree>, a git archive of a RenkuOS branch holding
#   headers/private, headers/tools, src/tools/cppunit, src/tests/UnitTester.*,
#   src/tests/kits/net/netservices2 and src/kits/network/libnetservices2.
#   (gcc2 cannot build libnetservices2: C++17.)
# Output: ~/ska/ut-<arch>-<tree>; run with run-ut.sh.
arch=$1; tree=$2
T=~/ska/$tree
case $arch in x86) run="setarch x86" ;; *) run="" ;; esac
out=~/ska/ut-$arch-$tree; rm -rf $out
mkdir -p $out/obj/cppunit $out/obj/ns2 $out/obj/test $out/lib \
	$out/resources/kits/service
CXX="$run g++ -std=gnu++17 -O1 -g -fPIC -Wno-multichar"
P=$T/headers/private
INC="-I$T/headers -I$T/headers/tools/cppunit -I$P/netservices2 -I$P/netservices -I$P/net -I$P"
for p in shared support app kernel system; do INC="$INC -I$P/$p"; done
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
for f in $T/src/kits/network/libnetservices2/*.cpp; do
	cc $out/obj/ns2 $f "-include sys/types.h"
done
for f in $T/src/tests/kits/net/netservices2/*.cpp; do
	cc $out/obj/test $f "-include sys/types.h -I$T/src/kits/network/libnetservices2"
done
cc $out/obj $T/src/tests/UnitTester.cpp "-I$T/src/tests"
[ $fail = 0 ] || exit 1

$CXX -shared -o $out/libcppunit.so $out/obj/cppunit/*.o -lbe 2>&1 | head
$CXX -o $out/UnitTester $out/obj/UnitTester.o -L$out -lcppunit -lbe 2>&1 | head
$CXX -shared -o $out/lib/netservicekit2test.so $out/obj/test/*.o \
	$out/obj/ns2/*.o -L$out -lcppunit -lbe -lbnetapi -lnetwork 2>&1 | head
cp $T/src/tests/kits/net/netservices2/*.py $out/resources/kits/service/
ls -l $out/UnitTester $out/libcppunit.so $out/lib/netservicekit2test.so \
	2>/dev/null | awk '{print "built", $NF}'
