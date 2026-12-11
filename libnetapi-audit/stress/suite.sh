#!/bin/bash
# libnetapi fix test suite on VM 108. Runs every test against the stock and
# the fixed libbnetapi.so built by build/mklib.sh, chosen with LIBRARY_PATH.
# Nothing is installed and no system file is changed.
cd ~/nltest/stress || exit 1
H=~/t15585/allsrc
CXX="g++ -O1 -g -Wno-multichar -I$H/headers/private/net -I$H/headers/private/shared -I$H/headers/os/add-ons/network_settings"
for p in fuzz dnsconc smsoak whichlib; do
	$CXX -o $p $p.cpp -lbnetapi -lnetwork -lbe 2>&1 | grep -i " error" | head -5
done
for p in nltest nltest2 nltest3; do
	$CXX -o $p ../$p.cpp -lbnetapi -lnetwork -lbe 2>&1 | grep -i " error" | head -5
done
ORIG_LP=${LIBRARY_PATH:-%A/lib:/boot/home/config/non-packaged/lib:/boot/home/config/lib:/boot/system/non-packaged/lib:/boot/system/lib}
run() { echo "### $*"; timeout -s KILL ${T:-60} "$@"; echo "(exit $?)"; }
guard() { echo "### guarded heap: $*"; LD_PRELOAD=libroot_debug.so MALLOC_DEBUG=g timeout -s KILL ${T:-60} "$@"; echo "(exit $?)"; }

for v in stock fixed; do
	export LIBRARY_PATH=$HOME/nltest/build/$v/lib:$ORIG_LP
	echo; echo "################ $v library"
	./whichlib
	echo "======== targeted tests"
	for t in netbuf-msg netbuf-archive netaddr-archive prefix less endpoint-bind bracket; do run ./nltest $t; done
	for n in 6 116 117 125 128; do run ./nltest linkparse $n; done
	guard ./nltest linkparse 128
	run ./nltest unflatten; guard ./nltest unflatten
	for s in 1024 65536 1048576 8388608; do run ./nltest sockmsg $s; done
	for t in netbuf-bytes unflatten32 v6 stale; do run ./nltest2 $t; done
	run ./nltest3
	echo "======== fuzz (guarded heap)"
	for seed in 1 2 3; do T=900 guard ./fuzz 100000 $seed; done
	echo "======== resolver concurrency"
	T=300 run ./dnsconc 150
	T=300 guard ./dnsconc 75
	echo "======== SocketMessenger soak"
	T=600 run ./smsoak 4 100 4194304
	T=600 run ./smsoak 8 200 65536
done
