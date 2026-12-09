#!/bin/bash
# cbench2.sh: per-process costs and jam overhead on the laptop.
export LIBRARY_PATH=%A/lib:/boot/home/config/non-packaged/lib:/boot/home/config/lib:/boot/system/non-packaged/lib:/boot/system/lib
O=~/cbench; mkdir -p $O; cd $O
echo 'int f(void){return 1;}' > e.c; echo 'int f(){return 1;}' > e.cpp; printf '#include <string>\n#include <map>\nint f(){std::map<int,std::string> m; return m.size();}\n' > s.cpp
t() { local s=$(date +%s%N); for i in $(seq 1 $1); do eval "$2" > /dev/null 2>&1; done; echo "$(( ($(date +%s%N)-s)/1000000/$1 )) ms  $2"; }
t 200 "/bin/true"
t 200 "sh -c true"
t 50 "gcc -c e.c -o e.o"
t 50 "g++ -c e.cpp -o e.o"
t 20 "g++ -c s.cpp -o s.o"
t 50 "as --version"
t 100 "ls /boot/system/lib"
echo "-- gcc -c e.c phases:"; gcc -c e.c -o e.o -ftime-report 2>&1 | grep -iE "TOTAL|phase opt|parsing" | head -4
cd ~/t15585/nvsrc
for tg in kernel_x86_64 net_server app_server libroot.so libbe.so; do
	s=$(date +%s%N); jam -q $tg > /dev/null 2>&1; echo "no-op jam $tg: $(( ($(date +%s%N)-s)/1000000 )) ms"
done
s=$(date +%s%N); jam -q -d0 -n kernel_x86_64 > /dev/null 2>&1; echo "jam -n kernel: $(( ($(date +%s%N)-s)/1000000 )) ms"
