# on the laptop: flush cost of the BFS variants on the USB disk /dev/disk/usb/0/0/raw ("fstest")
D=/dev/disk/usb/0/0/raw; M=/fstest; T=~/t15585; O=~/fc/res; mkdir -p $O
~/t15585/driveinfo $D 2>&1 | grep -q "Seagate BUP Slim BK" || ~/t15585/devinfo $D 2>&1 | grep -q "Seagate BUP Slim BK" || { echo "NOT THE TEST DISK"; exit 1; }
um() { for i in 1 2 3 4 5 6 7 8 9 10; do df | grep -q "$D" || return 0; unmount $M 2>/dev/null; sleep 2; done; echo "CANNOT UNMOUNT"; exit 1; }
for r in 1 2 3; do
	# a different order in every round, so drift does not always hit the same variant
	case $r in 1) L="fcstock fcraces fcflush fcboth fcfull";; 2) L="fcfull fcboth fcflush fcraces fcstock";; 3) L="fcflush fcstock fcfull fcraces fcboth";; esac
	for v in $L; do
		um; mkfs -t bfs -q -o "block_size 2048" $D fstest >/dev/null 2>&1 || { echo "mkfs failed"; exit 1; }; sleep 3; um
		mkdir -p $M; mount -t $v $D $M || { echo "$v: MOUNT FAILED"; exit 1; }
		listimage 1 | grep -q "/non-packaged/add-ons/kernel/file_systems/$v$" || { echo "$v: NOT LOADED"; exit 1; }
		echo "#### round $r $v $(date +%T)"
		if [ $r = 1 ]; then $T/build/fsyncbench $M/fb 200; rm -rf $M/fb; sync; fi
		$T/fsstall $M/t $D 50000 $O/$v-$r 100 > $O/$v-$r.txt 2>&1; grep "^create\|^delete" $O/$v-$r.txt
		rm -rf $M/t; sync; um
		mount -t bfs $D $M && checkfs -c $M 2>&1 | grep "not allocated\|already set\|could be freed" | tr -s '\t ' ' ' | tr '\n' ';'; echo
	done
done
um; echo "panics: $(grep -c "PANIC" /var/log/syslog)"; echo BENCH-DONE
