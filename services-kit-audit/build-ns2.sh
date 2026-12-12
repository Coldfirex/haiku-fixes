#!/bin/bash
# Build libnetservices2 from the shipped RenkuOS main sources plus nstest.cpp.
# Usage: build-ns2.sh x86|x86_64   (gcc2 cannot build libnetservices2)
# -include sys/types.h: RenkuOS main lacks Haiku 3aaa0b4fa4 (HttpSerializer.h).
W=~/ska
arch=$1
case $arch in x86) run="setarch x86"; L=/boot/system/develop/lib/x86 ;;
	*) run=""; L=/boot/system/develop/lib ;; esac
out=$W/ns2-$arch; rm -rf $out; mkdir -p $out
INC="-I$W/src/headers/private/netservices2 -I$W/src/headers/private/netservices -I$W/src/headers/private/net -I$W/src/headers/private"
for p in shared support; do INC="$INC -I$W/src/headers/private/$p"; done
fail=0
for f in $W/src/src/kits/network/libnetservices2/*.cpp $W/nstest.cpp; do
	b=$(basename $f .cpp)
	$run g++ -std=gnu++17 -include sys/types.h -c -O1 -g -Wno-multichar $INC $f -o $out/$b.o \
		> $out/$b.err 2>&1 || { echo "$arch: compile FAILED $b"; grep -i error $out/$b.err | head -5; fail=1; }
done
[ $fail = 0 ] || exit 1
$run g++ -o $out/nstest $out/*.o $L/libnetservices.a -lshared -lbe -lbnetapi \
	-lnetwork -lcrypto -lssl -lz 2>&1 | head -15
ls -l $out/nstest 2>/dev/null | awk '{print "built", $NF}'
