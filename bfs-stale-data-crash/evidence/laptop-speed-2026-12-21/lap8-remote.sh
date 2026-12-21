# lap8-remote.sh make|speed <variant> <n>: on the laptop. make: two test packages from the stock 3365 package
# (only package extract/create, no compiling): "stock" = unchanged files (version bumped), "ord" = bfs with the
# ordered-data fix (76688df9fd + fix). speed: speed.pl on the USB disk, full checkfs output after.
W=~/lap8; STOCK=~/perf/pkg/haiku-r1~beta6_hrev60072_3365-1-x86_64.hpkg; D=/dev/disk/usb/0/0/raw; M=/fstest
case $1 in
make) n=9810; for v in stock ord; do n=$((n+1)); rm -rf $W/c; mkdir -p $W/c $W/p-$v; package extract -C $W/c $STOCK || exit 1
	[ -f $W/c/kernel_x86_64 ] && [ -f $W/c/add-ons/kernel/file_systems/bfs ] || { echo WRONG PATHS; exit 1; }
	[ $v = ord ] && cp $W/bfs-ord $W/c/add-ons/kernel/file_systems/bfs
	sed -i 's/^version\t\(.*\)-[0-9]*$/version\t\1-'$n'/' $W/c/.PackageInfo; rm -f $W/p-$v/*; package create -C $W/c $W/p-$v/haiku-lap8.hpkg >/dev/null && echo "package $v ok $(grep ^version $W/c/.PackageInfo)"; done; rm -rf $W/c;;
speed) { ~/t15585/driveinfo $D 2>&1; ~/t15585/devinfo $D 2>&1; } | grep -q "Seagate BUP Slim BK" || { echo "NOT THE TEST DISK"; exit 1; }
	for i in 1 2 3 4 5; do df | grep -q "$D" || break; unmount $M 2>/dev/null; sleep 2; done; df | grep -q "$D" && { echo "CANNOT UNMOUNT"; exit 1; }
	mkfs -t bfs -q -o "block_size 2048" $D fstest >/dev/null 2>&1 || { echo "mkfs failed"; exit 1; }; mkdir -p $M; mount -t bfs $D $M || { echo "MOUNT FAILED"; exit 1; }
	echo "#### $2 $3 $(date +%T) kernel $(md5sum < /boot/system/kernel_x86_64 | cut -c1-8) bfs $(md5sum < /boot/system/add-ons/kernel/file_systems/bfs | cut -c1-8)"
	perl $W/speed.pl $M; unmount $M; mount -t bfs $D $M && { echo "== checkfs, full output:"; checkfs -c $M 2>&1 | tr '\r' '\n'; echo "checkfs rc $?"; }; unmount $M
	echo "panics $(grep -c PANIC /var/log/syslog)"; echo SPEED-END;;
esac
