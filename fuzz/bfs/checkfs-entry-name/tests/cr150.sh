# cr150.sh: checkfs on a directory with entries that can't be opened. Fresh BFS on the scratch disk, d/f01..f10 and d/g (a subdirectory)
# after them; the inode blocks of f03, f04 (two in a row) and f10 (the last file) are zeroed on the raw device while unmounted.
# Expected with the fix: three "could not be opened" lines named f03, f04, f10 with their own inode numbers.
DEV=/dev/disk/usb/0/0/raw; M=/mnt/cr; cd "$(dirname $0)"; df /boot | grep -q usb && { echo "BOOT ON USB, REFUSED"; exit 1; }; for m in /*; do [ "$m" = /boot ] && continue; df "$m" 2>/dev/null | grep -q usb/0/0 && unmount "$m"; done; df | grep -q "${DEV%/raw}" && { echo REFUSED; exit 1; }; mkdir -p $M
mkfs -t bfs -q $DEV cr || { echo MKFSFAILED; exit 1; }; mount -t bfs $DEV $M || { echo NOMOUNT; exit 1; }; [ ! -e $M/d ] || { echo "VOLUME NOT FRESH"; unmount $M; exit 1; }
mkdir $M/d; for i in 01 02 03 04 05 06 07 08 09 10; do echo "file $i" > $M/d/f$i; done; mkdir $M/d/g; echo x > $M/d/g/h
bs=$(stat -f -c %S $M); for f in f02 f03 f04 f05 f10 g; do echo "$f inode $(stat -c %i $M/d/$f)"; done; echo "block size $bs"
bad="$(stat -c %i $M/d/f03) $(stat -c %i $M/d/f04) $(stat -c %i $M/d/f10)"; [ $(echo $bad | wc -w) = 3 ] || { echo "NO INODE NUMBERS"; unmount $M; exit 1; }; sync; unmount $M || { sleep 3; unmount $M; } || { echo "UNMOUNT FAILED"; exit 1; }
for i in $bad; do dd if=/dev/zero of=$DEV bs=$bs seek=$i count=1 conv=notrunc 2> /dev/null; echo "zeroed inode block $i"; done
mount -t bfs $DEV $M || { echo NOMOUNT; exit 1; }
echo "find errors: $(find $M/d 2>&1 > /dev/null | wc -l)"; find $M/d 2>&1 > /dev/null | sed 's/^/  /'
echo "checkfs -c:"; checkfs -c $M 2>&1 | tr "\r" "\n" | grep -v "nodes processed"; echo "checkfs rc ${PIPESTATUS[0]}"
unmount $M || { sleep 3; unmount $M; }; echo CR150END
