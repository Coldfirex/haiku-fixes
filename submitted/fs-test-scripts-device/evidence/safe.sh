# refusal tests with stub tools: nothing here can write to a disk
cd ~/ut/final; mkdir -p stub mnt; for t in mkfs.fat mkfs.ext3 mkfs pkgman dumpe2fs; do printf '#!/bin/sh\necho "STUB %s $*"\n[ %s = pkgman ] || exit 1\n' $t $t > stub/$t; chmod +x stub/$t; done
export PATH=$HOME/ut/final/stub:$PATH; which mkfs.fat mkfs.ext3 pkgman
for s in fat_test extents_test; do
 echo "--- $s: no argument"; sh $s.sh; echo "rc $?"
 echo "--- $s: missing device"; sh $s.sh /dev/disk/nope/raw; echo "rc $?"
 echo "--- $s: boot disk (raw)"; sh $s.sh /dev/disk/scsi/1/0/0/raw; echo "rc $?"
 echo "--- $s: boot partition"; sh $s.sh $(df /boot | awk '/\/dev/{print $NF}'); echo "rc $?"
 echo "--- $s: free scratch disk, mkfs fails"; sh $s.sh /dev/disk/scsi/0/0/0/raw; echo "rc $?"
done
for s in fat_test extents_test; do echo "--- $s: //dev spelling of the boot disk"; sh $s.sh //dev/disk/scsi/1/0/0/./raw; echo "rc $?"
echo "--- $s: relative"; (cd /dev/disk/scsi/1/0/0; sh ~/ut/final/$s.sh raw; echo "rc $?"); done
