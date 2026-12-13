#!/bin/bash
# Build on VM 109 (or 108) in ~/ska: compiles libnetservices from the shipped
# RenkuOS main sources plus sktest.cpp, for each architecture given
# (gcc2 = primary on VM 109, x86 = secondary via setarch, x86_64 on VM 108).
# FIX=<dir>: use <dir>/<name>.cpp instead of a library source of the same
# name, and build into out-<arch>-<dir name> (for testing a fix).
W=~/ska
cd $W || exit 1
for arch in "$@"; do
	case $arch in
		x86) run="setarch x86" ;;
		*) run="" ;;
	esac
	out=$W/out-$arch${FIX:+-$(basename $FIX)}; rm -rf $out; mkdir -p $out
	INC="-I$W/src/src/kits/network/libnetservices -I$W/src/headers/private/netservices -I$W/src/headers/private/net -I$W/src/headers/private"
	for p in shared support app storage kernel system; do
		INC="$INC -I$W/src/headers/private/$p"; done
	# A private header in FIX (e.g. HttpRequest.h) wins over the tree's.
	[ -n "$FIX" ] && INC="-I$FIX $INC"
	fail=0
	for f in $W/src/src/kits/network/libnetservices/*.cpp $W/sktest.cpp; do
		b=$(basename $f .cpp)
		[ -n "$FIX" ] && [ -f $FIX/$b.cpp ] && { f=$FIX/$b.cpp; echo "$arch: using $f"; }
		$run g++ -c -O1 -g -Wno-multichar -DOPENSSL_ENABLED $INC $f \
			-o $out/$b.o > $out/$b.err 2>&1 \
			|| { echo "$arch: compile FAILED $b"; grep -i error $out/$b.err | head -5; fail=1; }
	done
	# FIX sources that are not libnetservices files (e.g. libbe's Url.cpp):
	# linked into sktest directly, ahead of the shared library copy.
	if [ -n "$FIX" ]; then
		for f in $FIX/*.cpp; do
			b=$(basename $f .cpp)
			[ -f $W/src/src/kits/network/libnetservices/$b.cpp ] && continue
			echo "$arch: adding $f"
			$run g++ -c -O1 -g -Wno-multichar $INC -I$W/src/headers/private/locale $f \
				-o $out/fix-$b.o > $out/fix-$b.err 2>&1 \
				|| { echo "$arch: compile FAILED $b"; grep -i error $out/fix-$b.err | head -5; fail=1; }
		done
	fi
	[ $fail = 0 ] || continue
	$run g++ -o $out/sktest $out/*.o -lshared -lbe -lbnetapi -lnetwork -lcrypto -lssl -lz \
		2>&1 | head -15
	ls -l $out/sktest 2>/dev/null | awk '{print "built", $NF}'
done
