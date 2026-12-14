# ix.sh <tag> <seconds>: filerace on a fresh 1 GB BFS image; count the index
# messages it causes; checkfs -c; query counts
T=$1; SEC=${2:-60}; M=/mnt/ix; I=/boot/home/bfsidx/ix.img
mkdir -p /boot/home/bfsidx $M; cd /boot/home/bfsidx
rm -f $I; dd if=/dev/zero of=$I bs=1M count=0 seek=1024 2>/dev/null
dev=$(diskimage register $I | grep -o '/dev/disk/virtual/files/[0-9]*/raw')
printf 'yes\nyes\n' | mkbfs -b 2048 $dev ix > /dev/null 2>&1 || mkfs -t bfs -q $dev ix
mount -t bfs $dev $M || { echo "mount failed"; exit 1; }
L0=$(wc -l < /var/log/syslog)
mkdir $M/t
timeout $((SEC+60)) stress-ng --filerace 2 -t ${SEC}s --temp-path $M/t --metrics-brief > $T.sng 2>&1; echo "stress-ng rc $?"
sync; sleep 2
tail -n +$((L0+1)) /var/log/syslog > $T.syslog
echo "syslog lines $(wc -l < $T.syslog)"
for p in 'Could not find value in index "size"' 'Could not find value in index "last_modified"' 'Could not find value in index "name"' 'is busy!' 'bfs:'; do
	echo "  $(grep -c "$p" $T.syslog)  $p"; done
echo "files $(find $M -type f | wc -l)"
for q in 'size>=0' 'last_modified>=0' 'name=*'; do echo "query $q: $(query -a -v $M "$q" 2>/dev/null | wc -l)"; done
checkfs -c $M > $T.checkfs 2>&1; echo "checkfs rc $?"; tail -n 8 $T.checkfs
unmount $M; diskimage unregister $I > /dev/null
