#!/bin/bash
# b13.sh <main|s13> <x86|x86_64>: build libnetservices2 + nstest from ~/prw/<tree>
W=~/prw; T=$W/$1; arch=$2
case $arch in x86) run="setarch x86"; L=/boot/system/develop/lib/x86 ;; *) run=""; L=/boot/system/develop/lib ;; esac
out=$W/out-$arch-$1; rm -rf $out; mkdir -p $out
INC="-I$T/src/kits/network/libnetservices2 -I$T/headers/private/netservices2 -I$T/headers/private/netservices -I$T/headers/private/net -I$T/headers/private"
for p in shared support; do INC="$INC -I$T/headers/private/$p"; done
fail=0
for f in $T/src/kits/network/libnetservices2/*.cpp $W/nstest.cpp; do
	b=$(basename $f .cpp)
	$run g++ -std=gnu++17 -c -O1 -g -Wall -Wno-multichar $INC $f -o $out/$b.o > $out/$b.err 2>&1 || { echo "$arch $1: compile FAILED $b"; grep -i error $out/$b.err | head -5; fail=1; }
done
[ $fail = 0 ] || exit 1
echo "$arch $1 HttpSession.cpp warnings: $(grep -c -i warning: $out/HttpSession.err)"
$run g++ -o $out/nstest $out/*.o $L/libnetservices.a -lshared -lbe -lbnetapi -lnetwork -lcrypto -lssl -lz 2>&1 | head -15
ls -l $out/nstest | awk '{print "built", $NF}'
