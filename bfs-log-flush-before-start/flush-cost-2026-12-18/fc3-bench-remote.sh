# on the laptop: PR 2 v3 flush cost (stock / #1563 + flush v2 / #1563 + flush v3) on the USB disk, 1 folder, 50000 files
D=/dev/disk/usb/0/0/raw; M=/fstest; T=~/t15585; O=~/fc3/res; mkdir -p $O
~/t15585/driveinfo $D 2>&1 | grep -q "Seagate BUP Slim BK" || ~/t15585/devinfo $D 2>&1 | grep -q "Seagate BUP Slim BK" || { echo "NOT THE TEST DISK"; exit 1; }
um() { for i in 1 2 3 4 5 6 7 8 9 10; do df | grep -q "$D" || return 0; unmount $M 2>/dev/null; sleep 2; done; echo "CANNOT UNMOUNT"; exit 1; }
for r in 1 2 3; do
	# a different order in every round, so drift does not always hit the same variant
	case $r in 1) L="fcstock fcboth2 fcboth3";; 2) L="fcboth3 fcstock fcboth2";; 3) L="fcboth2 fcboth3 fcstock";; esac
	for v in $L; do
		um; mkfs -t bfs -q -o "block_size 2048" $D fstest >/dev/null 2>&1 || { echo "mkfs failed"; exit 1; }; sleep 3; um
		mkdir -p $M; mount -t $v $D $M || { echo "$v: MOUNT FAILED"; exit 1; }
		listimage 1 | grep -q "/non-packaged/add-ons/kernel/file_systems/$v$" || { echo "$v: NOT LOADED"; exit 1; }
		echo "#### round $r $v $(date +%T)"
		$T/fsstall $M/t $D 50000 $O/$v-$r 1 > $O/$v-$r.txt 2>&1; grep "^create\|^delete" $O/$v-$r.txt
		rm -rf $M/t; sync; um
		mount -t bfs $D $M && checkfs -c $M 2>&1 | grep "not allocated\|already set\|could be freed" | tr -s '\t ' ' ' | tr '\n' ';'; echo
	done
done
um; echo "panics: $(grep -c "PANIC" /var/log/syslog)"; echo BENCH-DONE
