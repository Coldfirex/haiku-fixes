# ft165.sh usb <raw device> | boot (laptop): file_cache_truncated_read_test (ftr) with the old-memory marker: hogs first leaves freed pages
# filled with 0x01, so old memory reads as 0x01 and any other wrong byte comes from the disk. usb: on a fresh BFS whose first 1 GiB is
# zeros (old disk data reads as zeros, which ftr accepts). boot: in ~/b161 on the boot disk (not zeroed).
W=~/b161; md5sum /boot/system/kernel_x86_64 /boot/system/add-ons/kernel/file_systems/bfs | cut -c1-8
if [ "$1" = usb ]; then
	D=$2; M=/fcz; df /boot | grep -q usb && { echo "BOOT ON USB, REFUSED"; exit 1; }
	for m in /*; do [ "$m" = /boot ] && continue; df "$m" 2>/dev/null | grep -q usb/0/0 && unmount "$m"; done
	case $(df /boot | grep -o '/dev/disk[^ ]*') in ${D%raw}*) echo "that is the boot disk"; exit 1;; esac
	unmount $M 2> /dev/null; mkdir -p $M
	dd if=/dev/zero of=$D bs=1048576 count=1024 2>&1 | tail -1
	mkfs -t bfs -q -o "block_size 2048" $D fcz > /dev/null 2>&1 || { echo "mkfs failed"; exit 1; }
	mount -t bfs $D $M || { echo NOMOUNT; exit 1; }; DIR=$M
else
	DIR=$W
fi
cd $W; [ -x hogs2 ] && [ -x ftr ] || { echo "hogs2/ftr NOT BUILT"; exit 1; }
for r in 1 2 3; do echo "-- memory free $r ($1)"; ./hogs2 1500 30 > /dev/null; ./ftr $DIR 60; echo "ftr rc $?"; done
echo "-- memory low ($1)"; ./hogs2 1500 30 > /dev/null; ./hogs2 1500 75 > hogs2.out & h=$!; sleep 8; ./ftr $DIR 60; echo "ftr rc $?"; wait $h; tr "\n" ";" < hogs2.out; echo
if [ "$1" = usb ]; then
	sync; cd /; unmount $M && mount -t bfs $D $M && checkfs -c $M > /var/shared_memory/fz.txt 2>&1; echo "checkfs exit $?"; unmount $M
	tr '\r' '\n' < /var/shared_memory/fz.txt | grep -v '^ *$\|nodes processed'
fi
echo FT165END
