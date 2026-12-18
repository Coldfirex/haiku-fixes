#!/bin/sh
# runs on the VM: haiku package with only scsi_periph replaced by ~/rw/b/scsi_periph-fix
cd ~/rw || exit 1; F=add-ons/kernel/generic/scsi_periph
P=$(ls /system/packages/haiku-r1*.hpkg | grep -v -e _devel -e source | head -1); echo "base package $P"
rm -rf c p; mkdir c p; package extract -C c $P || exit 1
[ -f c/$F ] || { echo WRONG PATH; exit 1; }
echo "packaged scsi_periph $(md5sum < c/$F | cut -c1-32), built stock $(md5sum < b/scsi_periph-stock | cut -c1-32)"
cp b/scsi_periph-fix c/$F || exit 1
sed -i 's/^version\t\(.*\)-[0-9]*$/version\t\1-9412/' c/.PackageInfo; grep ^version c/.PackageInfo
package create -C c p/haiku-rw10.hpkg > /dev/null && echo PACKAGE-OK; rm -rf c
