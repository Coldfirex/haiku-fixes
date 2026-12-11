#!/bin/bash
# BSecureSocket copy test. $1 = lib dir root holding stock/ and fixed/
# (each with libbnetapi.so), $2 = run prefix ("" or "setarch x86"),
# $3 = port base. Builds sscopy, starts two "openssl s_server -rev".
cd ~/ssc || exit 1
P=$2
$P g++ -O0 -g -o sscopy-$3 sscopy.cpp -lbnetapi -lnetwork -lbe 2>&1 | grep -i error | head
[ -f key.pem ] || openssl req -x509 -newkey rsa:2048 -nodes -keyout key.pem -out cert.pem \
	-days 2 -subj /CN=localhost > /dev/null 2>&1
run() { echo "### $*"; timeout -s KILL 30 "$@" 2>&1 | grep -v "^$" | head -20; echo "(exit ${PIPESTATUS[0]})"; }
for v in stock fixed; do
	echo "======== $v"
	L=$1/$v
	for p in $3 $(($3 + 1)); do
		openssl s_server -4 -accept $p -cert cert.pem -key key.pem -rev -quiet < /dev/null > /dev/null 2>&1 &
		echo $! >> srv.pids
	done
	sleep 2
	G="env LIBRARY_PATH=$L:/boot/system/lib LD_PRELOAD=libroot_debug.so MALLOC_DEBUG=g"
	[ -n "$P" ] && G="env LIBRARY_PATH=$L:/boot/system/lib/x86 LD_PRELOAD=libroot_debug.so MALLOC_DEBUG=g"
	run $P $G ./sscopy-$3 unconnected
	run $P $G ./sscopy-$3 proxy
	run $P $G ./sscopy-$3 connected $3
	kill $(cat srv.pids) 2>/dev/null; rm -f srv.pids
	sleep 1
done
