#!/bin/bash
# B5: build idnatest against a Url.cpp with the IDNA code compiled in, using
# ICU headers unpacked (not installed) into ~/ska/icu-<arch> from the
# HaikuPorts devel packages: icu_devel 57 (gcc2 primary), icu74_x86_devel
# (x86 secondary), icu74_devel (x86_64). The libraries are the installed ones.
# Usage: build-idna.sh <arch> <Url.cpp> <out name>; arch gcc2|x86|x86_64
W=~/ska
arch=$1; src=$2; name=$3
case $arch in
	gcc2) run=""; std=""; icuinc=$W/icu-gcc2/develop/headers
		lib=$(ls /boot/system/lib/libicuuc.so.57* | head -1) ;;
	x86) run="setarch x86"; std="-std=gnu++17"
		icuinc=$W/icu-x86/develop/headers/x86
		lib=$(ls /boot/system/lib/x86/libicuuc.so.74* | head -1) ;;
	x86_64) run=""; std="-std=gnu++17"; icuinc=$W/icu-x86_64/develop/headers
		lib=$(ls /boot/system/lib/libicuuc.so.74* | head -1) ;;
esac
out=$W/idna-$arch-$name; mkdir -p $out
INC="-I$W/urlhdr -I$W/src/headers/os/support -I$W/src/headers/private/support -I$W/src/headers/private/shared -I$W/src/headers/private/locale -I$icuinc"
$run g++ $std -O1 -g -Wno-multichar -DHAIKU_TARGET_PLATFORM_HAIKU $INC \
	$W/idnatest.cpp $src -o $out/idnatest -lbe $lib > $out/build.err 2>&1 \
	|| { echo "$arch $name: build FAILED"; grep -i error $out/build.err | head -5; exit 1; }
echo "### $arch $name: idnatest (ICU $(basename $lib))"
$run $out/idnatest; echo "(exit $?)"
