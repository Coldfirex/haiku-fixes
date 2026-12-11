cd ~/nl2; B=~/nl2/b-$1; P=""; [ $1 = x86 ] && P="setarch x86"; SYSLIB=/boot/system/lib; [ $1 = x86 ] && SYSLIB=/boot/system/lib/x86
H=~/t15585/allsrc; [ $1 != x86_64 ] && H=~/nltest32/build32/common
$P g++ -O0 -g -Wno-multichar -I$H/headers/private/net -o $B/nl2 nl2.cpp -lbnetapi -lnetwork -lbe 2>&1 | grep -v warning | head -3
for v in stock cookie; do echo "[$v] persist-null: $(cd $B && timeout -s KILL 45 $P env LIBRARY_PATH=$B/$v:$SYSLIB MALLOC_DEBUG=g ./nl2 persist-null 2>&1 | tail -1) rc=${PIPESTATUS[0]}"; done
for v in stock proxy; do echo "[$v] route-null: $(cd $B && timeout -s KILL 45 $P env LIBRARY_PATH=$B/$v:$SYSLIB LD_PRELOAD="$B/libnl2fake.so libroot_debug.so" MALLOC_DEBUG=g ./nl2 route-null 2>&1 | tail -1)"; done
