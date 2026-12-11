#!/bin/bash
# Run the nl2 tests. $1 = gcc2|x86|x86_64.
ARCH=$1; cd ~/nl2 || exit 1
case $ARCH in
x86_64) P=""; H=~/t15585/allsrc; SYSLIB=/boot/system/lib ;;
gcc2) P=""; H=~/nltest32/build32/common; SYSLIB=/boot/system/lib ;;
x86) P="setarch x86"; H=~/nltest32/build32/common; SYSLIB=/boot/system/lib/x86 ;;
esac
B=~/nl2/b-$ARCH
INC="-I$H/src/libs/compat/freebsd_network -I$H/src/libs/compat/freebsd_wlan -I$H/headers/private/net -idirafter $H/headers/private"
quiet() { grep -v -iE "warning|note:|In file included|^ +from |^ *[0-9]* \||^ *\|" ; }
$P g++ -O0 -g -Wno-multichar -I$H/headers/private/net -o $B/nl2 nl2.cpp -lbnetapi -lnetwork -lbe 2>&1 | quiet | head
$P g++ -O0 -g -shared -fPIC -Wno-multichar $INC -o $B/libnl2fake.so nl2fake.cpp 2>&1 | quiet | head
run() { # variant mode...
	local v=$1; shift
	echo "### [$v] $*"
	(cd $B && timeout -s KILL 45 $P env LIBRARY_PATH=$B/$v:$SYSLIB LD_PRELOAD="$B/libnl2fake.so libroot_debug.so" \
		MALLOC_DEBUG=g ./nl2 "$@" > $B/out.txt 2>&1; echo "$?" > $B/rc.txt)
	grep -v "^$" $B/out.txt | grep -v "^allocation\|^alignment\|thread: \|^flags: " | head -14
	echo "(exit $(cat $B/rc.txt))"
}
S=/boot/system/settings
WN=$S/network/wireless_networks
had=0; [ -e $WN ] && had=1
rm -rf ~/nl2/ns-before; cp -a $S/network ~/nl2/ns-before
for v in stock cookie; do run $v persist; run $v persist-null; done
[ $had = 0 ] && [ -e $WN ] && { echo "wireless_networks after the test: $(wc -c < $WN) bytes; removing (it did not exist before)"; rm -f $WN; }
diff -r ~/nl2/ns-before $S/network && echo "network settings unchanged" || echo "network settings DIFFER (see above)"
for v in stock abstract; do run $v copy; done
for v in stock scan; do run $v scan-hang; run $v scan-leak; done
for v in stock proxy; do run $v proxy; run $v route-null; run $v route-real; done
for v in smbase smsize; do run $v msg-big; run $v msg-send; done
echo "### NetAddressTest (main vs branch)"
for v in stock test; do
	$P g++ -O0 -Wno-multichar -o $B/nat-$v $B/$v/src/tests/kits/net/NetAddressTest.cpp -lbnetapi -lnetwork -lbe 2>&1 | quiet | head -3
	echo "[$v] $($P env LIBRARY_PATH=$B/stock:$SYSLIB $B/nat-$v 2>&1 | tail -1)"
done
