cd ~/ut; while ps | grep -v grep | grep -qE "seq\.sh|oldyes\.sh|extok\.sh"; do sleep 5; done
cd final; D=/dev/disk/scsi/0/0/0/raw; df | grep -F /dev/disk/scsi/0/ && { echo mounted, stop; exit 1; }
md5sum fat_test.sh extents_test.sh; sh safe.sh > safe.log 2>&1; grep -E '^---|^rc|in use|fail|Usage' safe.log
export LIBRARY_PATH="$(cat ../uuid/dir):%A/lib:/boot/home/config/non-packaged/lib:/boot/home/config/lib:/boot/system/non-packaged/lib:/boot/system/lib"
printf '#!/bin/sh\ncase "$*" in *TEST_FILE0*) echo "fake fsx: failing"; exit 1;; esac\nsleep 1\nexit 0\n' > fake; printf '#!/bin/sh\nexit 0\n' > ok; chmod +x fake ok
r() { l="$1"; shift; timeout 1500 bash "$@" < /dev/null > "$l.log" 2>&1; echo "#### $l rc $? ($(grep -E 'PASSED|fail$' $l.log | tr '\n' ' ')) $(date)"; df | grep -F /dev/disk/scsi/0/ && { echo still mounted, stop; exit 1; }; }
for s in fat_test extents_test; do for k in fake ok; do sed "s|/bin/fsx|$PWD/$k|g" $s.sh > $s-$k.sh; r $s-$k $s-$k.sh $D; done; r $s-real $s.sh $D; done
echo FINAL-END
