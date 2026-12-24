# lap5-remote.sh make|soak: on the laptop. make: test package (kernel main 76688df9fd + bfs-journal-ioerror bfs)
# from the stock 3092 package (only package extract/create, no compiling). soak: stress-ng on the USB disk, checkfs after each run.
W=~/lap5; STOCK=~/perf/pkg/haiku-r1~beta6_hrev60072_3092-1-x86_64.hpkg; D=/dev/disk/usb/0/0/raw; M=/fstest
disk() { { ~/t15585/driveinfo $D 2>&1; ~/t15585/devinfo $D 2>&1; } | grep -q "Seagate BUP Slim BK" || { echo "NOT THE TEST DISK"; exit 1; }; }
case $1 in
make) rm -rf $W/c; mkdir -p $W/c $W/p; package extract -C $W/c $STOCK || exit 1
	[ -f $W/c/kernel_x86_64 ] && [ -f $W/c/add-ons/kernel/file_systems/bfs ] || { echo WRONG PATHS; exit 1; }
	cp $W/kernel_x86_64 $W/c/kernel_x86_64; cp $W/bfs-ioe $W/c/add-ons/kernel/file_systems/bfs
	sed -i 's/^version\t\(.*\)-[0-9]*$/version\t\1-9501/' $W/c/.PackageInfo; rm -f $W/p/*
	package create -C $W/c $W/p/haiku-lap5.hpkg >/dev/null && echo "package ok $(grep ^version $W/c/.PackageInfo)"; rm -rf $W/c;;
soak) disk
	for i in 1 2 3 4 5; do df | grep -q "$D" || break; unmount $M 2>/dev/null; sleep 2; done; df | grep -q "$D" && { echo "CANNOT UNMOUNT"; exit 1; }
	mkfs -t bfs -q -o "block_size 2048" $D fstest >/dev/null 2>&1 || { echo "mkfs failed"; exit 1; }; mkdir -p $M; mount -t bfs $D $M || { echo "MOUNT FAILED"; exit 1; }
	echo "#### soak $(date +%T) kernel $(md5sum < /boot/system/kernel_x86_64 | cut -c1-8) bfs $(md5sum < /boot/system/add-ons/kernel/file_systems/bfs | cut -c1-8)"
	for s in filerace dir rename dentry metamix; do for r in 1 2; do
		mkdir -p $M/w; cd $M/w; stress-ng --$s 2 -t 60 --temp-path $M/w 2>&1 | grep -a "successful\|fail\|unsucc\|skipped" | tail -3; cd /; rm -rf $M/w
		u=0; for t in $(seq 1 20); do unmount $M 2>/dev/null && { u=1; break; }; sleep 3; done
		[ $u = 1 ] || { echo "UNMOUNT BUSY after 60 s; processes:"; ps | grep -a "stress\|Tracker\|query" | head -5; exit 1; }
		[ $t -gt 1 ] && echo "unmount needed $t tries"
		mount -t bfs $D $M || { echo "REMOUNT FAILED"; exit 1; }
		checkfs -c $M > /tmp/lap5-cf.txt 2>&1; rc=$?
		echo "== $s $r: checkfs rc $rc, panics $(grep -c PANIC /var/log/syslog); full output:"; tr '\r' '\n' < /tmp/lap5-cf.txt | grep -av '^ *$'
	done; done
	unmount $M; echo "unmount rc $?"; echo "SOAK-END";;
esac
