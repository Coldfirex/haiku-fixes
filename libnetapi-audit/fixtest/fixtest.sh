#!/bin/bash
# Run on VM 108 in ~/nltest/fix. Patched sources are linked into the test
# binaries (they interpose on libbnetapi); nothing is installed.
cd ~/nltest/fix || exit 1
H=~/t15585/allsrc
INC="-I. -I$H/headers/private/net -I$H/headers/private/shared"
g++ -O0 -g -Wno-multichar $INC -o nltest-fix ../nltest.cpp NetworkAddress.cpp NetworkAddressResolver.cpp \
	-lbnetapi -lnetwork -lbe 2>&1 | grep -i error | head
g++ -O0 -g -Wno-multichar -I. -o dnsexp-fix dnsexp.cpp NetworkAddress.cpp NetworkAddressResolver.cpp \
	-I$H/headers/private/shared -lbnetapi -lnetwork -lbe 2>&1 | grep -i error | head
g++ -O0 -g -o dnsexp-stock dnsexp.cpp -lbnetapi -lnetwork -lbe 2>&1 | grep -i error | head
run() { echo "### $*"; timeout -s KILL 30 "$@"; echo "(exit $?)"; }
echo "===== PrefixLength / operator< with the fix"
run ./nltest-fix prefix
run ./nltest-fix less
echo "===== regression: the other BNetworkAddress tests with the fix"
run ./nltest-fix bracket
run ./nltest-fix linkparse 6
run ./nltest-fix endpoint-bind
for s in 1024 49152; do run ./nltest-fix sockmsg $s; done

HOSTS=/boot/system/settings/network/hosts
cp -p $HOSTS ~/nltest/hosts.backup
dns() {
	echo "===== DNS cache: $1"
	cp -p ~/nltest/hosts.backup $HOSTS
	echo "10.11.12.1 nltest-dns.example" >> $HOSTS
	./$1 & pid=$!
	sleep 2
	cp -p ~/nltest/hosts.backup $HOSTS
	echo "10.11.12.2 nltest-dns.example" >> $HOSTS
	wait $pid
}
dns dnsexp-stock
dns dnsexp-fix
cp -p ~/nltest/hosts.backup $HOSTS
cmp ~/nltest/hosts.backup $HOSTS && echo "hosts file restored"
