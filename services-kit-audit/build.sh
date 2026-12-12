#!/bin/bash
# Build on VM 109 (or 108) in ~/ska: compiles libnetservices from the shipped
# RenkuOS main sources plus sktest.cpp, for each architecture given
# (gcc2 = primary on VM 109, x86 = secondary via setarch, x86_64 on VM 108).
W=~/ska
cd $W || exit 1
for arch in "$@"; do
	case $arch in
		x86) run="setarch x86" ;;
		*) run="" ;;
	esac
	out=$W/out-$arch; rm -rf $out; mkdir -p $out
	INC="-I$W/src/headers/private/netservices -I$W/src/headers/private/net -I$W/src/headers/private"
	for p in shared support app storage kernel system; do
		INC="$INC -I$W/src/headers/private/$p"; done
	fail=0
	for f in $W/src/src/kits/network/libnetservices/*.cpp $W/sktest.cpp; do
		b=$(basename $f .cpp)
		$run g++ -c -O1 -g -Wno-multichar -DOPENSSL_ENABLED $INC $f \
			-o $out/$b.o > $out/$b.err 2>&1 \
			|| { echo "$arch: compile FAILED $b"; grep -i error $out/$b.err | head -5; fail=1; }
	done
	[ $fail = 0 ] || continue
	$run g++ -o $out/sktest $out/*.o -lshared -lbe -lbnetapi -lnetwork -lcrypto -lssl -lz \
		2>&1 | head -15
	ls -l $out/sktest 2>/dev/null | awk '{print "built", $NF}'
done
