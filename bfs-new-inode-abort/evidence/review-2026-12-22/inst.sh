#!/bin/sh
# nia-inst.sh <bfs file> <version suffix>: haiku package with ~/nia/kernel_x86_64
# and the given bfs, installed for the next boot.
B=$1; S=$2; cd ~/nia || exit 1
P=$(ls /system/packages/haiku-r1*-x86_64.hpkg | head -1); echo "from $P"
rm -rf c p; mkdir c p
package extract -C c $P || exit 1
cp kernel_x86_64 c/kernel_x86_64 && cp $B c/add-ons/kernel/file_systems/bfs || exit 1
sed -i "s/^version\t\(.*\)-[0-9]*\$/version\t\1-$S/" c/.PackageInfo
grep -P "^version\t" c/.PackageInfo
package create -C c p/haiku-nia.hpkg > /dev/null || exit 1
rm -rf c
pkgman install -y ~/nia/p/haiku-nia.hpkg 2>&1 | tail -1
sync
