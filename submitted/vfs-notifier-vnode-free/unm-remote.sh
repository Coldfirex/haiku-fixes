#!/bin/bash
# unm-remote.sh <rounds>: unmount right after deleting a file that is being written; BFS, FAT, exFAT on the scratch disk
N=$1; DEV=/dev/disk/scsi/0/0/0/raw; M=/unmt; exec > ~/unm.log 2>&1; echo "kernel $(md5sum /boot/system/kernel_x86* | cut -c1-8)"
df | grep -q "$DEV" && { echo "scratch disk is mounted, stopping"; echo UNM-END; exit 1; }
head -c 16m /dev/urandom > ~/unm.src; S=$(md5sum < ~/unm.src | cut -c1-32); mkdir -p $M
for fs in bfs fat exfat; do
	mkfs -t $fs -q $DEV unmt > ~/unm-mkfs.log 2>&1 || { echo "$fs: mkfs failed: $(tail -1 ~/unm-mkfs.log)"; continue; }
	ok=0 busy=0 forced=0 bad=0 max=0
	for i in $(seq 1 $N); do
		mount -t $fs $DEV $M || { echo "$fs round $i: mount failed"; break; }
		[ $i -gt 1 ] && [ "$(md5sum < $M/keep | cut -c1-32)" != $S ] && bad=$((bad+1))
		cp ~/unm.src $M/keep
		p=; for j in 1 2 3; do dd if=/dev/zero of=$M/f$j bs=64k count=3000 > /dev/null 2>&1 & p="$p $!"; done
		sleep 0.$((i%10)); [ $((i%3)) = 0 ] && sleep 1; rm -f $M/f1 $M/f2 $M/f3; kill $p 2>/dev/null; wait $p 2>/dev/null
		a=$(date +%s%N); if unmount $M 2> ~/unm.err; then ok=$((ok+1)); else busy=$((busy+1)); [ $busy = 1 ] && cat ~/unm.err
			for k in $(seq 1 60); do sleep 0.5; unmount $M 2>/dev/null && break; done; df | grep -q "$DEV" && { echo "$fs round $i: still mounted"; echo UNM-END; exit 1; }; fi
		t=$(( ($(date +%s%N)-a)/1000000 )); [ $t -gt $max ] && max=$t
	done
	mount -t $fs $DEV $M && { [ "$(md5sum < $M/keep | cut -c1-32)" = $S ] || bad=$((bad+1)); ls $M | grep -c "^f[123]" | sed "s/^/$fs leftover files: /"; [ $fs = bfs ] && checkfs -c $M 2>&1 | grep -iE "error|missing|freed|not used|could" | head; unmount $M; }
	echo "$fs: first unmount ok $ok, refused $busy, longest $max ms, bad $bad"
done; echo "panics $(grep -c PANIC /var/log/syslog)"; rm -f ~/unm.src; echo UNM-END
