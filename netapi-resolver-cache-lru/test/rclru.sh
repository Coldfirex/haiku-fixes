#!/bin/bash
# Resolver cache LRU test (hf netapi-resolver-cache-lru). Usage:
#   rclru.sh <libshared root> <arch>...    arch: x86_64 | gcc2 | x86
# ~/rclru holds stock/ and fixed/ (headers/os, src/kits/network/libnetapi,
# exported from upstream/main and the fix branch), common/ (upstream/main
# headers/private and the freebsd compat headers) and lrutest.cpp. For each
# arch it builds stock and fixed libbnetapi.so, compares their exported
# symbols with the installed library, then runs lrutest against the
# installed, stock-built and fixed-built library through LIBRARY_PATH.
# Nothing is installed.
W=~/rclru; C=$W/common; G=$1; shift
LP=${LIBRARY_PATH:-%A/lib:/boot/home/config/non-packaged/lib:/boot/home/config/lib:/boot/system/non-packaged/lib:/boot/system/lib}

run_arch() { if [ "$1" = x86 ]; then shift; setarch x86 "$@"; else shift; "$@"; fi; }
syms() { nm -D --defined-only "$1" | awk '{print $3}' | sort; }

for arch in "$@"; do
	echo; echo "######## $arch"
	case $arch in
	x86_64) sub=x86_64; cpu=x86_64; inst=/boot/system/lib ;;
	gcc2)   sub=x86; cpu=x86_gcc2; inst=/boot/system/lib ;;
	x86)    sub=x86; cpu=x86; inst=/boot/system/lib/x86 ;;
	esac
	shared=$G/$cpu/release/kits/shared/libshared.a
	[ -f $shared ] || { echo "missing $shared"; continue; }
	syms $inst/libbnetapi.so > $W/inst-$arch.syms
	for v in stock fixed; do
		d=$W/$v; out=$W/lib-$arch-$v; mkdir -p $out/obj
		INC="-I$d/headers/os/net -I$d/headers/os/add-ons/network_settings"
		INC="$INC -I$d/src/kits/network/libnetapi"
		for p in app net shared storage support locale system system/arch/$sub
		do INC="$INC -I$C/headers/private/$p"; done
		INC="$INC -I$C/src/libs/compat/freebsd_network"
		INC="$INC -I$C/src/libs/compat/freebsd_wlan -idirafter $C/headers/private"
		fail=0
		for f in $d/src/kits/network/libnetapi/*.cpp; do
			b=$(basename $f .cpp)
			run_arch $arch g++ -c -O2 -fPIC -Wno-multichar -DOPENSSL_ENABLED \
				-DOPENSSL_API_COMPAT=10101 -DOPENSSL_NO_DEPRECATED=1 $INC $f \
				-o $out/obj/$b.o > $out/obj/$b.err 2>&1 \
				|| { echo "$arch $v: compile FAILED $b"; grep -i error $out/obj/$b.err | head -3; fail=1; }
		done
		[ $fail = 0 ] || continue 2
		run_arch $arch g++ -shared -Wl,-soname=libbnetapi.so -o $out/libbnetapi.so \
			$out/obj/*.o $shared -lbe -lnetwork -lssl -lcrypto 2>&1 | head -5
		syms $out/libbnetapi.so > $W/$v-$arch.syms
		echo "$v-built: $(wc -l < $W/$v-$arch.syms) symbols," \
			"diff vs installed: $(diff $W/inst-$arch.syms $W/$v-$arch.syms | grep -c '^[<>]') lines"
	done
	run_arch $arch g++ -O2 -I$W/stock/headers/os/net $W/lrutest.cpp \
		-o $W/lrutest-$arch -lbnetapi -lnetwork -lbe || continue
	for v in installed stock fixed; do
		lp=$inst; [ $v != installed ] && lp=$W/lib-$arch-$v
		echo "--- $arch, $v library:"
		LIBRARY_PATH=$lp:$LP run_arch $arch timeout 60 $W/lrutest-$arch
		echo "exit $?"
	done
done
