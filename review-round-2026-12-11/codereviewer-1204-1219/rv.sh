#!/bin/bash
# Review-round tests for PRs 1204-1208, 1219 (2026-12-11).
# rv.sh build ARCH | phase1 ARCH | phase2 ARCH, ARCH = x86_64|gcc2|x86.
# One libbnetapi.so per branch, each built from that branch's own sources
# (base = ba4356ca6d, the branches' base on main). Nothing is installed.
MODE=$1; ARCH=$2; R=~/rv; cd $R || exit 1
case $ARCH in
x86_64) P=""; H=~/t15585/allsrc; SH=$H/generated/objects/haiku/x86_64/release/kits/shared/libshared.a; SYS=system/arch/x86_64; SYSLIB=/boot/system/lib ;;
gcc2) P=""; H=~/nltest32/build32/common; SH=~/t15585/gatesrc/generated/objects/haiku/x86_gcc2/release/kits/shared/libshared.a; SYS=system/arch/x86; SYSLIB=/boot/system/lib ;;
x86) P="setarch x86"; H=~/nltest32/build32/common; SH=~/t15585/gatesrc/generated/objects/haiku/x86/release/kits/shared/libshared.a; SYS=system/arch/x86; SYSLIB=/boot/system/lib/x86 ;;
esac
DBG=$SYSLIB/libroot_debug.so
B=$R/b-$ARCH
VARIANTS="sm smsize bounds prefix brackets"
quiet() { grep -v -iE "warning|note:|In file included|^ +from |^ *[0-9]* \||^ *\|" ; }

cc() { # dir file
	local INC="-I$1/headers/os/net -I$1/headers/os/add-ons/network_settings -I$1/src/kits/network/libnetapi"
	for p in app net shared storage support locale system $SYS; do INC="$INC -I$H/headers/private/$p"; done
	INC="$INC -I$H/src/libs/compat/freebsd_network -I$H/src/libs/compat/freebsd_wlan -idirafter $H/headers/private"
	$P g++ -c -O2 -fPIC -Wno-multichar -DOPENSSL_ENABLED -DOPENSSL_API_COMPAT=10101 -DOPENSSL_NO_DEPRECATED=1 \
		$INC $1/src/kits/network/libnetapi/$2 -o $1/obj/${2%.cpp}.o > $1/obj/${2%.cpp}.err 2>&1 \
		|| { echo "$ARCH $(basename $1) FAILED $2"; grep -v "warning\|note:\|In file\|from " $1/obj/${2%.cpp}.err | head -5; }
	grep -i "warning" $1/obj/${2%.cpp}.err | head -3
}
link() { $P g++ -shared -Wl,-soname=libbnetapi.so -o $1/libbnetapi.so $1/obj/*.o $SH -lbe -lnetwork -lssl -lcrypto 2>&1 | head -3; }

if [ $MODE = build ]; then
	rm -rf $B; mkdir -p $B
	for v in base $VARIANTS; do mkdir -p $B/$v/obj && (cd $B/$v && tar xf $R/$v.tar); done
	for f in $B/base/src/kits/network/libnetapi/*.cpp; do cc $B/base $(basename $f); done
	link $B/base
	nm -D --defined-only $B/base/libbnetapi.so | awk '{print $3}' | sort > $B/base.syms
	for v in $VARIANTS; do
		cp $B/base/obj/*.o $B/$v/obj/
		changed=""
		for f in $B/$v/src/kits/network/libnetapi/*.cpp; do
			cmp -s $f $B/base/src/kits/network/libnetapi/$(basename $f) || { changed="$changed $(basename $f)"; cc $B/$v $(basename $f); }
		done
		link $B/$v
		nm -D --defined-only $B/$v/libbnetapi.so | awk '{print $3}' | sort > $B/$v.syms
		echo "$ARCH $v: recompiled$changed; exported symbols vs base: $(diff $B/base.syms $B/$v.syms | grep -c '^[<>]') lines differ"
	done
	TI="-I$H/headers/private/net -I$H/headers/private/shared -I$B/base/headers/os/add-ons/network_settings"
	for t in Bounds:bounds Prefix:prefix Bracket:brackets; do
		n=${t%%:*}; v=${t##*:}
		$P g++ -O0 -Wno-multichar -o $B/test-$v $B/$v/src/tests/kits/net/NetworkAddress${n}Test.cpp -lbnetapi -lnetwork -lbe 2>&1 | quiet | head -3
	done
	for p in nltest smsoak sockmsgdiag; do
		$P g++ -O1 -Wno-multichar $TI -o $B/$p $R/$p.cpp -lbnetapi -lnetwork -lbe 2>&1 | quiet | head -3
	done
	$P g++ -O0 -g -Wno-multichar -I$H/headers/private/net -o $B/nl2 $R/nl2.cpp -lbnetapi -lnetwork -lbe 2>&1 | quiet | head -3
	$P g++ -O0 -g -shared -fPIC -Wno-multichar -I$H/src/libs/compat/freebsd_network -I$H/src/libs/compat/freebsd_wlan \
		-I$H/headers/private/net -idirafter $H/headers/private -o $B/libnl2fake.so $R/nl2fake.cpp 2>&1 | quiet | head -3
	$P g++ -O1 -o $B/tsst $R/tsst.cpp -lnetwork 2>&1 | quiet | head -3
	ls $B | tr '\n' ' '; echo
	exit 0
fi

cd $B || exit 1
run() { # lib, command...
	local v=$1; shift
	echo "### [$v] $*"
	timeout -s KILL ${T:-60} $P env LIBRARY_PATH=$B/$v:$SYSLIB "$@" 2>&1 | grep -v "^$" | tail -${N:-30}
	echo "(exit ${PIPESTATUS[0]})"
}
rung() { # lib, command... under the guarded heap
	local v=$1; shift
	echo "### [$v, guarded heap] $*"
	timeout -s KILL ${T:-60} $P env LIBRARY_PATH=$B/$v:$SYSLIB LD_PRELOAD=$DBG MALLOC_DEBUG=g "$@" 2>&1 \
		| grep -v "^$" | grep -v "^allocation\|^alignment\|thread: \|^flags: " | tail -${N:-30}
	echo "(exit ${PIPESTATUS[0]})"
}

if [ $MODE = phase1 ]; then
	echo "======== 1204: tcp_shutdown_select_test, installed tcp module $(listimage 1 | grep -o '/[^ ]*protocols/tcp' | head -1)"
	T=120 N=3 run base ./tsst
	echo "======== 1206: NetworkAddressBoundsTest"
	for v in base bounds; do rung $v ./test-bounds; done
	echo "======== 1207: NetworkAddressPrefixTest, main vs main + this commit only"
	for v in base prefix; do N=4 run $v ./test-prefix; done
	echo "======== 1208: NetworkAddressBracketTest"
	for v in base brackets; do run $v ./test-brackets; done
	echo "======== 1205: messages of 64 KiB and 1 MiB"
	for v in base sm; do for s in 65536 1048576; do N=4 run $v ./nltest sockmsg $s; done; done
	echo "======== 1205: soak, one messenger, several senders, checksummed replies"
	for v in base sm; do
		T=600 N=3 run $v ./smsoak 4 60 2097152
		T=300 N=3 run $v ./smsoak 8 200 65536
		T=300 N=3 run $v ./smsoak 16 300 8192
	done
	echo "======== 1219: size cap (1205 alone vs 1205 + 1219)"
	for v in sm smsize; do
		for m in msg-big msg-send; do
			echo "### [$v] nl2 $m"
			timeout -s KILL 45 $P env LIBRARY_PATH=$B/$v:$SYSLIB LD_PRELOAD="$B/libnl2fake.so libroot_debug.so" \
				MALLOC_DEBUG=g ./nl2 $m > $B/out.txt 2>&1; echo "(exit $?)" >> $B/out.txt
			grep -v "^$" $B/out.txt | grep -v "^allocation\|^alignment\|thread: \|^flags: " | head -14
		done
	done
	exit 0
fi

if [ $MODE = phase2 ]; then
	echo "======== tcp module: $(listimage 1 | grep -o '/[^ ]*protocols/tcp' | head -1)"
	echo "======== 1204: tcp_shutdown_select_test"
	T=120 N=3 run base ./tsst
	echo "======== 1205: destroy the messenger while the peer stays connected, 1 MiB"
	T=900 N=6 run base ./sockmsgdiag 1048576 ${ROUNDS_BASE:-20}
	T=1500 N=6 run sm ./sockmsgdiag 1048576 ${ROUNDS:-300}
	T=1500 N=6 run smsize ./sockmsgdiag 1048576 ${ROUNDS:-300}
	for v in base sm; do N=4 run $v ./nltest sockmsg 1048576; done
	exit 0
fi
