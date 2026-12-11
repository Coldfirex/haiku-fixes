#!/bin/bash
# Runs on VM 109: rebuild the fixed 32-bit libbnetapi (gcc2, x86) with the BSocketMessenger Unset() change, and build the test programs.
W=~/nltest32
C=$W/build32/common
G=~/t15585/gatesrc/generated/objects/haiku

cpu_arch() { [ "$1" = gcc2 ] && echo x86_gcc2 || echo x86; }
run_arch() { if [ "$1" = gcc2 ]; then shift; "$@"; else shift; setarch x86 "$@"; fi; }

buildlib() {
	arch=$1; v=$2
	d=$W/build32/$v; out=$W/lib-$arch-$v; mkdir -p $out $out/obj
	INC="-I$d/headers/os/net -I$d/headers/os/add-ons/network_settings -I$d/src/kits/network/libnetapi"
	for p in app net shared storage support locale system system/arch/x86; do INC="$INC -I$C/headers/private/$p"; done
	INC="$INC -I$C/src/libs/compat/freebsd_network -I$C/src/libs/compat/freebsd_wlan -idirafter $C/headers/private"
	fail=0
	for f in $d/src/kits/network/libnetapi/*.cpp; do
		b=$(basename $f .cpp)
		run_arch $arch g++ -c -O2 -fPIC -Wno-multichar -DOPENSSL_ENABLED -DOPENSSL_API_COMPAT=10101 \
			-DOPENSSL_NO_DEPRECATED=1 $INC $f -o $out/obj/$b.o > $out/obj/$b.err 2>&1 \
			|| { echo "$arch $v: compile FAILED $b.cpp"; grep -i error $out/obj/$b.err | head -5; fail=1; }
	done
	[ $fail = 0 ] || return 1
	run_arch $arch g++ -shared -Wl,-soname=libbnetapi.so -o $out/libbnetapi.so $out/obj/*.o \
		$G/$(cpu_arch $arch)/release/kits/shared/libshared.a -lbe -lnetwork -lssl -lcrypto 2>&1 | head -5
	ls -l $out/libbnetapi.so | awk '{print "built", $NF, $5, "bytes"}'
}

cp ~/abt/SocketMessenger.cpp $W/build32/fixed/src/kits/network/libnetapi/SocketMessenger.cpp
TI="-I$C/headers/private/net -I$C/headers/private/shared"
for arch in gcc2 x86; do
	buildlib $arch fixed
	nm -D $W/lib-$arch-fixed/libbnetapi.so | grep -qw shutdown && echo "$arch fixed lib has the shutdown call"
	run_arch $arch g++ -O1 -Wno-multichar $TI -o ~/abt/smd-$arch ~/abt/sockmsgdiag.cpp -lbnetapi -lnetwork -lbe 2>&1 | grep -v multi-char | head -3
	for t in tcp_connection_test tcp_reset_send_test; do
		run_arch $arch g++ -Wno-multichar -o ~/abt/$t-$arch ~/abt/$t.cpp -lnetwork 2>&1 | grep -v multi-char | head -3
	done
done
ls ~/abt/smd-gcc2 ~/abt/smd-x86 ~/abt/tcp_connection_test-gcc2 ~/abt/tcp_reset_send_test-x86 | tr '\n' ' '
