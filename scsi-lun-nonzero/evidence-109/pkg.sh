#!/bin/sh
# runs on VM 109: package with the fixed scsi bus manager
cd ~/scsi || exit 1
P=$(ls /system/packages/haiku-r1*-x86_gcc2.hpkg | head -1); echo "base package $P"
rm -rf c p; mkdir c p; package extract -C c $P || exit 1
[ -f c/add-ons/kernel/bus_managers/scsi ] || { echo WRONG PATH; exit 1; }
echo "packaged stock scsi: $(md5sum < c/add-ons/kernel/bus_managers/scsi | cut -c1-32), built stock: $(md5sum < b/scsi-stock | cut -c1-32)"
rm c/add-ons/kernel/bus_managers/scsi; cp b/scsi-fix c/add-ons/kernel/bus_managers/scsi
sed -i 's/^version\t\(.*\)-[0-9]*$/version\t\1-9401/' c/.PackageInfo; grep ^version c/.PackageInfo
package create -C c p/haiku-scsi.hpkg > /dev/null && echo PACKAGE-OK; rm -rf c
