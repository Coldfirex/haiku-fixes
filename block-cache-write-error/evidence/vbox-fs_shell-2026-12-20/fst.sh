# fst.sh <bfs_shell>: mount a filled image, cut the file short while mounted, then list
# directories that are not cached yet: their blocks now read short (0 bytes past the end).
B=$1; cd ~/bcw || exit 1; rm -f img fifo; dd if=/dev/zero of=img bs=1M count=32 2>/dev/null
$B --initialize -n img fstest > init.out 2>&1 || { echo "init failed"; cat init.out; exit 1; }
printf 'mkdir /myfs/d\ncp -r :/boot/system/develop/headers/os /myfs/d\nsync\nexit\n' | $B img > fill.out 2>&1
echo "fill rc $?, used: $(printf 'ls /myfs/d/os\nexit\n' | $B img 2>&1 | grep -ac "")-line listing"
for s in 1024 4096; do
	cp img cut; mkfifo fifo
	timeout -k 5 60 $B cut < fifo > cut.out 2>&1 & P=$!
	exec 3>fifo; echo "ls /myfs" >&3; sleep 3
	truncate -s ${s}K cut
	for d in app device drivers game interface kernel locale mail media midi2 net storage support translation; do
		echo "ls /myfs/d/os/$d" >&3; done
	echo "exit" >&3; exec 3>&-; wait $P; rc=$?
	echo "== cut to ${s}K while mounted: rc $rc, $(grep -ac "" cut.out) lines"
	grep -a -i "could not\|error\|fail\|panic\|fault\|signal\|abort" cut.out | sort | uniq -c | head -8 | cut -c1-160
	rm -f cut fifo
done
rm -f img
