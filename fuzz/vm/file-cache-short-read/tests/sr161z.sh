# sr161z.sh <raw device> (laptop USB disk): file_cache short-read test on a fresh BFS whose free space is zeros (first 1 GiB zeroed, then mkfs), so that
# old disk data (the separate BFS bug #1658 fixes) reads as zeros, which sr2 accepts: only old memory (bug 1/2) counts as wrong.
D=$1; M=/fcz; df /boot | grep -q usb && { echo "BOOT ON USB, REFUSED"; exit 1; }; for m in /*; do [ "$m" = /boot ] && continue; df "$m" 2>/dev/null | grep -q usb/0/0 && unmount "$m"; done; case $(df /boot | grep -o '/dev/disk[^ ]*') in ${D%raw}*) echo "that is the boot disk"; exit 1;; esac
md5sum /boot/system/kernel_x86_64 /boot/system/add-ons/kernel/file_systems/bfs | cut -c1-8; unmount $M 2> /dev/null; mkdir -p $M
dd if=/dev/zero of=$D bs=1048576 count=1024 2>&1 | tail -1; mkfs -t bfs -q -o "block_size 2048" $D fcz > /dev/null 2>&1 || { echo "mkfs failed"; exit 1; }; mount -t bfs $D $M || { echo NOMOUNT; exit 1; }
cd ~/b161; ./hogs 1500 20 > /dev/null # leaves pages of a known kind (bytes 0x01) behind
for r in 1 2 3; do echo "-- memory free $r"; ./sr2 $M/f2.dat 60 1024 6; done
for r in 1 2 3; do echo "-- memory low $r"; ./hogs 40 135 > hogs.out & h=$!; sleep 8; ./sr2 $M/f2.dat 120 1024 6; wait $h; tr '\n' ';' < hogs.out; echo; done
rm -f $M/f2.dat; sync; cd /; unmount $M && mount -t bfs $D $M && checkfs -c $M > /var/shared_memory/fz.txt 2>&1; echo "checkfs exit $?"; unmount $M; tr '\r' '\n' < /var/shared_memory/fz.txt | grep -v '^ *$\|nodes processed'; rmdir $M; echo SR161END
