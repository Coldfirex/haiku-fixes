#!/bin/bash
# Build and run the in-tree BUrl unit tests (src/tests/kits/support/UrlTest.cpp)
# against a given Url.cpp, as a UnitTester add-on. Uses UnitTester and
# libcppunit.so from build-ut.sh (~/ska/ut-<arch>-<tree>). The add-on is linked
# with -Bsymbolic, so UrlTest calls the BUrl built into it, not libbe's.
# Usage: build-urlut.sh x86|x86_64 <ut tree> <Url.cpp> <name>
#   UrlTest.cpp and SupportKitTestAddon.cpp are in ~/ska/urlut-src,
#   main's Url.h in ~/ska/urlhdr.
arch=$1; tree=$2; src=$3; name=$4
case $arch in x86) run="setarch x86" ;; *) run="" ;; esac
T=~/ska/$tree; ut=~/ska/ut-$arch-$tree; out=~/ska/urlut-$arch-$name
rm -rf $out; mkdir -p $out/lib
INC="-I$HOME/ska/urlhdr -I$T/headers/tools/cppunit -I$T/headers/private/support -I$T/headers/private/shared -I$T/src/tests"
$run g++ -std=gnu++17 -O1 -g -fPIC -Wno-multichar -shared -Wl,-Bsymbolic $INC \
	~/ska/urlut-src/SupportKitTestAddon.cpp ~/ska/urlut-src/UrlTest.cpp $src \
	-o $out/lib/urltest.so -L$ut -lcppunit -lbe > $out/build.err 2>&1 \
	|| { echo "$arch $name: build FAILED"; grep -i error $out/build.err | head -5; exit 1; }
cp $ut/UnitTester $out/
cd $out
echo "### $arch $name: UnitTester SupportKit (UrlTest, Url.cpp $src)"
LIBRARY_PATH=$ut:$LIBRARY_PATH $run timeout -s KILL 120 ./UnitTester SupportKit 2>&1 | tail -25
echo "(exit ${PIPESTATUS[0]})"
