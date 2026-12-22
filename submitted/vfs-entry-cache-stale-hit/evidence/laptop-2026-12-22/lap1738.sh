#!/bin/sh
# lap1738.sh <label>: 3 x 60 s cerace on /fstest/d1738, full checkfs after each.
cd ~/l1738 || exit 1
echo "== $1 kernel $(md5sum < /boot/system/kernel_x86_64 | cut -c1-8) bfs $(md5sum < /boot/system/add-ons/kernel/file_systems/bfs | cut -c1-8) up $(uptime | cut -c1-30)"
df /fstest | grep -i "device\|volume\|name" | head -3
n0=$(grep -c "requested!" /var/log/syslog)
for r in 1 2 3; do
	rm -rf /fstest/d1738; mkdir -p /fstest/d1738; sync
	./cerace /fstest/d1738 60 > cr-$1-$r.txt 2>&1
	echo "round $r: $(grep -a '^CERACE' cr-$1-$r.txt)"
	rm -rf /fstest/d1738; sync
	# remount first: checkfs on a volume with removed, still busy inodes
	# panics without #1511 (FileSystemVisitor reference underflow)
	unmount /fstest; echo "unmount exit $?"; mount -t bfs /dev/disk/usb/0/0/raw /fstest; echo "mount exit $?"
	echo "-- checkfs round $r"; checkfs -c /fstest 2>&1; echo "checkfs exit $?"
done
echo "requested! lines this run: $(( $(grep -c 'requested!' /var/log/syslog) - n0 ))"
echo LAP1738-END
