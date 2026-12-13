#!/bin/bash
# As build-urlut.sh, with Url.cpp's IDNA code compiled in (ICU headers
# unpacked into ~/ska/icu-<arch>, see build-idna.sh) and the UrlTest.cpp
# taken from $US (default ~/ska/urlut-src).
# Usage: [US=<dir>] build-urlut2.sh x86|x86_64 <ut tree> <Url.cpp> <name>
arch=$1; tree=$2; src=$3; name=$4
W=~/ska; US=${US:-$W/urlut-src}
case $arch in
	x86) run="setarch x86"; icuinc=$W/icu-x86/develop/headers/x86
		lib=$(ls /boot/system/lib/x86/libicuuc.so.74* | head -1) ;;
	*) run=""; icuinc=$W/icu-x86_64/develop/headers
		lib=$(ls /boot/system/lib/libicuuc.so.74* | head -1) ;;
esac
T=$W/$tree; ut=$W/ut-$arch-$tree; out=$W/urlut-$arch-$name
rm -rf $out; mkdir -p $out/lib
INC="-I$W/urlhdr -I$T/headers/tools/cppunit -I$T/headers/private/support -I$T/headers/private/shared -I$T/src/tests -I$W/src/headers/private/locale -I$icuinc"
$run g++ -std=gnu++17 -O1 -g -fPIC -Wno-multichar -shared -Wl,-Bsymbolic \
	-DHAIKU_TARGET_PLATFORM_HAIKU $INC \
	$US/SupportKitTestAddon.cpp $US/UrlTest.cpp $src \
	-o $out/lib/urltest.so -L$ut -lcppunit -lbe $lib > $out/build.err 2>&1 \
	|| { echo "$arch $name: build FAILED"; grep -i error $out/build.err | head -5; exit 1; }
cp $ut/UnitTester $out/
cd $out
echo "### $arch $name: UnitTester SupportKit (UrlTest $US, Url.cpp $src, ICU $(basename $lib))"
LIBRARY_PATH=$ut:$LIBRARY_PATH $run timeout -s KILL 120 ./UnitTester SupportKit 2>&1 | tail -25
echo "(exit ${PIPESTATUS[0]})"
