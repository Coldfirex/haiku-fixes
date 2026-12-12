#!/bin/sh
# bv7.sh (on VM 108): main f3139561f5 + #1183 + NDP leave fix (variant N) and + the IPv6 lock-order fix (L); builds
# network modules of each into ~/al/v6/A|B/<install path>, arp with the arptest probe, and mcloop6.
. /boot/system/boot/SetupEnvironment
cd ~/al/src || exit 1
git fetch -q --depth 1 origin f3139561f586060685e26d5041556935ac5ee377 || exit 1
git checkout -q -f FETCH_HEAD && git clean -qfd -e generated -e conf.done && git apply ~/al/archrules.diff || exit 1
echo "base: $(git log --oneline -1 | cut -c1-60)"
O=generated/objects/haiku/x86_64/release/add-ons/kernel/network
MODS="stack ipv4 ipv6 icmp icmp6 udp tcp unix arp ethernet_frame ipv6_datagram loopback_frame ethernet loopback tunnel notifications policy"
rm -rf ~/al/v6/N ~/al/v6/L; mkdir -p ~/al/v6
for v in N L; do
	if [ $v = N ]; then git -c user.name=x -c user.email=x@x am -q ~/al/p7/0001-*.patch ~/al/p7/0002-*.patch || exit 1
	else git -c user.name=x -c user.email=x@x am -q ~/al/p7/0003-*.patch || exit 1; fi
	awk -f ~/mc/probe.awk src/add-ons/kernel/network/datalink_protocols/arp/arp.cpp > /tmp/arp.cpp && cp /tmp/arp.cpp src/add-ons/kernel/network/datalink_protocols/arp/arp.cpp
	echo "$v tree: $(git log --oneline -1 | cut -c1-70); probe lines: $(grep -c arptest src/add-ons/kernel/network/datalink_protocols/arp/arp.cpp)"
	rm -rf $O
	cd generated
	for k in 1 2; do
		jam -q -j2 $(for m in $MODS; do [ $m = arp ] && echo "<module>arp" || echo $m; done) > ~/al/jam-v6-$v.log 2>&1; rc=$?
		[ $rc = 0 ] && break
	done
	cd ..
	echo "$v jam rc=$rc; $(grep -a 'error:\|know how' ~/al/jam-v6-$v.log | sort -u | head -5 | tr '\n' ' ')"
	git checkout -q -- src/add-ons/kernel/network/datalink_protocols/arp/arp.cpp
	(cd $O && find . -type f -perm -u+x ! -name '*.o' ! -name '*.a') | sed 's#^\./##' | while read f; do
		d=$(dirname "$(dirname "$f")"); n=$(basename "$f")
		case "$f" in */bluetooth/*|ppp/*|dns_resolver/*) continue;; esac
		[ "$d" = . ] && t=$n || t=$d/$n
		mkdir -p ~/al/v6/$v/$(dirname $t); cp $O/$f ~/al/v6/$v/$t
	done
	echo "$v modules: $(cd ~/al/v6/$v && find . -type f | sed 's#^\./##' | sort | tr '\n' ' ')"
done
gcc -Wall -O2 -o ~/al/mcloop6 ~/al/mcloop6.c -lnetwork 2>&1 | head -5
cd ~/al/v6 && for f in $(cd N && find . -type f); do cmp -s N/$f L/$f || echo "differs: $f"; done
echo "=== bv6 done"
