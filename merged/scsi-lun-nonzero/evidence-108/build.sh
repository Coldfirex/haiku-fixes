#!/bin/sh
# runs on VM 109: build stock and fixed scsi bus manager (gcc2 primary) in ~/scsi
export LIBRARY_PATH=$LIBRARY_PATH:/boot/system/lib
cd ~/scsi || exit 1
BASE=f975fabb3d9d985ec3e350f2ae782d17a5ecf5b6
[ -d src ] || git clone -q --shared ~/Desktop/sources/haiku src || { echo CLONE FAILED; exit 1; }
cd src && { git cat-file -e $BASE 2>/dev/null || git fetch -q https://github.com/RenkuOS/Source.git $BASE || git fetch -q https://github.com/RenkuOS/Source.git main; }; git checkout -q --detach $BASE || { echo CHECKOUT FAILED; exit 1; }
git log --oneline -1
mkdir -p generated ~/scsi/b && cd generated
[ -f build/BuildConfig ] || ../configure > ../../conf.log 2>&1 || { echo CONFIGURE FAILED; tail ../../conf.log; exit 1; }
O=objects/haiku/x86_64/release/add-ons/kernel/bus_managers/scsi
for v in stock fix3; do
  (cd .. && git checkout -q -f -- src/add-ons/kernel/bus_managers/scsi headers/private/drivers/scsi_cmds.h && { [ $v = stock ] || git apply ~/scsi/scsi3.patch; }) || { echo PATCH $v FAILED; exit 1; }
  (cd .. && git diff --stat)
  sleep 2; rm -rf $O
  jam -q -j2 scsi > ~/scsi/jam-$v.log 2>&1; rc=$?
  echo "$v jam rc=$rc warnings: $(grep 'bus_managers/scsi' ~/scsi/jam-$v.log | grep -c 'warning:')"
  [ $rc = 0 ] || { tail -15 ~/scsi/jam-$v.log; exit 1; }
  cp $O/scsi ~/scsi/b/scsi-$v || exit 1
done
(cd .. && git checkout -q -f -- .)
cd ~/scsi/b; md5sum scsi-*; ls -l scsi-*
echo "BUILD-DONE"
