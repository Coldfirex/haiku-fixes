#!/bin/bash
# Run on VM 108 in ~/nltest. Uses the installed libbnetapi (stock RenkuOS).
cd ~/nltest || exit 1
H=~/t15585/allsrc
g++ -O0 -g -Wno-multichar -o nltest nltest.cpp -I$H/headers/private/net \
	-I$H/headers/private/shared -lbnetapi -lnetwork -lbe 2>&1 | grep -v warning | head -20
[ -x nltest ] || exit 1

run() {
	echo "### nltest $*"
	timeout -s KILL 30 ./nltest "$@"
	echo "(exit $?)"
}
rung() {
	echo "### guarded heap: nltest $*"
	LD_PRELOAD=libroot_debug.so MALLOC_DEBUG=g timeout -s KILL 30 ./nltest "$@"
	echo "(exit $?)"
}

run netbuf-msg
run netbuf-archive
run netaddr-archive
run prefix
run linkparse 6
run linkparse 20
run linkparse 128
rung linkparse 128
run unflatten
rung unflatten
run less
for s in 1024 65536 1048576 8388608; do run sockmsg $s; done
run endpoint-bind
run bracket
