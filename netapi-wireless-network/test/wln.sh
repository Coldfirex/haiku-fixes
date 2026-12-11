#!/bin/bash
# wlnet test. $1 = lib root with stock/ and fixed/, $2 = "" or "setarch x86",
# $3 = header root (private headers + compat), $4 = lib dir of the system.
cd ~/wln || exit 1
P=$2; H=$3
INC="-I$H/src/libs/compat/freebsd_network -I$H/src/libs/compat/freebsd_wlan -I$H/headers/private/net -idirafter $H/headers/private"
tag=$(echo "$P" | tr -d ' ')
$P g++ -O0 -g -Wno-multichar $INC -o wlnet$tag wlnet.cpp -lbnetapi -lnetwork -lbe 2>&1 | grep -v -iE "warning|In file included|from |^\s*$" | head
$P g++ -O0 -g -shared -fPIC -Wno-multichar $INC -o libwlfake$tag.so wlfake.cpp 2>&1 | grep -v -iE "warning|In file included|from |^\s*$" | head
run() { echo "### ${*: -1}"; timeout -s KILL 30 "$@" 2>&1 | grep -v "^$" | head -12; echo "(exit ${PIPESTATUS[0]})"; }
for v in stock fixed; do
	echo "======== $v"
	PRE="$HOME/wln/libwlfake$tag.so libroot_debug.so"
	for m in flags noname longssid scan; do
		run $P env LIBRARY_PATH=$1/$v:$4 LD_PRELOAD="$PRE" MALLOC_DEBUG=g ./wlnet$tag $m
	done
done
