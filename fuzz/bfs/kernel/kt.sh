# kt.sh <images...>: mount each crafted BFS image with the running kernel's
# bfs and run the fuzz script's operations on it; prints a line per step
M=/mnt/fz; mkdir -p $M
for img in "$@"; do
	echo "== $img"
	cp ~/bfsk/img/$img /tmp/k.img || continue
	dev=$(diskimage register /tmp/k.img | grep -o '/dev/disk/virtual/files/[0-9]*/raw')
	[ -n "$dev" ] || { echo "register failed"; continue; }
	sync
	if mount -t bfs $dev $M 2>/tmp/k.err; then
		echo "mounted"; sync
		for c in "ls -l $M" "ls -l $M/dir" "ls -l $M/big" "ls -lR $M/deep" \
			"listattr -l $M/attrs" "listattr -l $M/dir/f1" \
			"cat $M/small" "cat $M/medium" "cat $M/dir/f7" "cat $M/link" \
			"query -v $M name==*7*" "query -v $M size>1000" \
			"query -v $M last_modified>0" "checkfs -c $M" "mkdir $M/new" \
			"cp /boot/home/bfsk/build.sh $M/new/h" "touch $M/big/zz_new" \
			"ln -s $M/small $M/new/sl" "mv $M/dir/f3 $M/new/f3" \
			"rm $M/dir/f4" "rm -r $M/deep" "mkindex -d $M -t int32 fuzzidx" \
			"sync" "ls -l $M/big"; do
			echo "step: $c"; sync
			timeout 60 $c > /dev/null 2>&1; echo "  rc $?"
		done
		unmount $M; echo "unmount rc $?"
	else
		echo "mount failed: $(cat /tmp/k.err)"
	fi
	diskimage unregister /tmp/k.img > /dev/null
	rm -f /tmp/k.img
	echo "done $img"
done
echo "ALL DONE"
