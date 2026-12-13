#!/bin/bash
# Build asynctest (S14) against the libnetservices objects build.sh made.
# Usage: build-async.sh arch [fix]   -> ~/ska/out-<arch>[-fix]/asynctest
W=~/ska
arch=$1; out=$W/out-$arch${2:+-$2}
case $arch in x86) run="setarch x86" ;; *) run="" ;; esac
INC="-I$W/src/headers/private/netservices -I$W/src/headers/private/net -I$W/src/headers/private"
for p in shared support app; do INC="$INC -I$W/src/headers/private/$p"; done
$run g++ -c -O1 -g -Wno-multichar $INC $W/asynctest.cpp -o $out/asynctest.obj \
	> $out/asynctest.err 2>&1 || { echo "$arch: compile FAILED"; head -5 $out/asynctest.err; exit 1; }
objs=$(ls $out/*.o | grep -v '/sktest.o$')
$run g++ -o $out/asynctest $out/asynctest.obj $objs -lshared -lbe -lbnetapi -lnetwork \
	-lcrypto -lssl -lz 2>&1 | head -15
ls -l $out/asynctest 2>/dev/null | awk '{print "built", $NF}'
