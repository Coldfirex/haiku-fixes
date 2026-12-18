#!/bin/sh
# runs on VM: build stock and fixed scsi_periph in ~/rw/src (own clone)
export LIBRARY_PATH=$LIBRARY_PATH:/boot/system/lib
ARCH=$1; BASE=1bc93cc89c2a61d0f6d344dc6cd14a6e6bab1a9d
mkdir -p ~/rw/b; cd ~/rw || exit 1
[ -d src ] || git clone -q --shared ~/Desktop/sources/haiku src || { echo CLONE FAILED; exit 1; }
cd src && { git cat-file -e $BASE^{commit} 2>/dev/null || git fetch -q https://github.com/RenkuOS/Source.git main; }; git checkout -q --detach $BASE || { echo CHECKOUT FAILED; exit 1; }
git log --oneline -1; mkdir -p generated && cd generated
[ -f build/BuildConfig ] || ../configure > ~/rw/conf.log 2>&1 || { echo CONFIGURE FAILED; exit 1; }
O=objects/haiku/$ARCH/release/add-ons/kernel/generic/scsi_periph
for v in stock fix; do
  (cd .. && git checkout -q -f -- src/add-ons/kernel/generic/scsi_periph && { [ $v = stock ] || git apply ~/rw/rw10.patch; }) || { echo PATCH $v FAILED; exit 1; }
  sleep 2; rm -rf $O; jam -q -j2 scsi_periph > ~/rw/jam-$v.log 2>&1; rc=$?
  echo "$v jam rc=$rc warnings: $(grep 'scsi_periph' ~/rw/jam-$v.log | grep -c 'warning:')"; [ $rc = 0 ] || { tail -15 ~/rw/jam-$v.log; exit 1; }
  cp $O/scsi_periph ~/rw/b/scsi_periph-$v || exit 1
done
(cd .. && git checkout -q -f -- .)
cd ~/rw/b; md5sum *; for v in stock fix; do echo "$v $(nm -S scsi_periph-$v | grep -i "read_write\|is_invalid_opcode" | tr '\n' ' ')"; done
echo BUILD-DONE
