#!/bin/bash
# 32-bit libnetapi test on VM 109 (x86_gcc2h). For both architectures, gcc2
# (primary) and x86 (gcc 15, secondary, via setarch x86), build stock and
# fixed libbnetapi.so from the shipped sources and upstream/main private
# headers, compare exported symbols with the installed library, then run the
# tests with each library chosen through LIBRARY_PATH. Nothing is installed.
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

syms() { nm -D --defined-only "$1" | awk '{print $3}' | sort; }

for arch in gcc2 x86; do
	echo; echo "################################ arch $arch"
	inst=/boot/system/lib/libbnetapi.so; [ $arch = x86 ] && inst=/boot/system/lib/x86/libbnetapi.so
	buildlib $arch stock && buildlib $arch fixed || continue
	syms $inst > $W/inst-$arch.syms
	for v in stock fixed; do syms $W/lib-$arch-$v/libbnetapi.so > $W/$v-$arch.syms; done
	echo "exported symbols: installed $(wc -l < $W/inst-$arch.syms), stock-built $(wc -l < $W/stock-$arch.syms), fixed-built $(wc -l < $W/fixed-$arch.syms)"
	echo "--- installed vs stock-built:"; diff $W/inst-$arch.syms $W/stock-$arch.syms | head -8
	echo "--- stock-built vs fixed-built:"; diff $W/stock-$arch.syms $W/fixed-$arch.syms | head -8

	TI="-I$C/headers/private/net -I$C/headers/private/shared -I$W/build32/fixed/headers/os/add-ons/network_settings"
	mkdir -p $W/bin-$arch
	for p in nltest nltest2 nltest3 fuzz dnsconc smsoak whichlib; do
		run_arch $arch g++ -O1 -Wno-multichar $TI -o $W/bin-$arch/$p $W/src/$p.cpp -lbnetapi -lnetwork -lbe \
			> $W/bin-$arch/$p.err 2>&1 || { echo "test compile FAILED $arch $p"; grep -i error $W/bin-$arch/$p.err | head -4; }
	done
	cd $W/bin-$arch
	sysdirs=/boot/home/config/non-packaged/lib:/boot/system/non-packaged/lib:/boot/system/lib
	for v in stock fixed; do
		export LIBRARY_PATH=$W/lib-$arch-$v:$sysdirs
		echo; echo "======== $arch, $v library"
		run_arch $arch ./whichlib
		R() { echo "### $*"; T=${T:-60}; run_arch $arch timeout -s KILL $T "$@"; echo "(exit $?)"; T=; }
		# The guarded heap goes to the test only (not to setarch or timeout,
		# which must stay able to kill it), from the test's own architecture.
		dbg=/boot/system/lib/libroot_debug.so; [ $arch = x86 ] && dbg=/boot/system/lib/x86/libroot_debug.so
		Rg() { echo "### guarded heap: $*"; run_arch $arch timeout -s KILL ${T:-60} env LD_PRELOAD=$dbg MALLOC_DEBUG=g "$@"; echo "(exit $?)"; T=; }
		for t in netbuf-msg netbuf-archive netaddr-archive prefix less endpoint-bind bracket; do R ./nltest $t; done
		for n in 6 116 117 125 128; do R ./nltest linkparse $n; done
		R ./nltest unflatten; Rg ./nltest unflatten
		for s in 1024 65536 1048576; do R ./nltest sockmsg $s; done
		for t in netbuf-bytes unflatten32 v6 stale; do R ./nltest2 $t; done
		R ./nltest3
		T=900 Rg ./fuzz 30000 7
		T=600 R ./fuzz 200000 8
		T=300 R ./dnsconc 90
		T=600 R ./smsoak 4 60 2097152
		T=300 R ./smsoak 8 200 65536
		T=300 R ./smsoak 16 300 8192
	done
	cd $W
done
