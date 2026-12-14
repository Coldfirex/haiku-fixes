# B2 reproducer: fresh 4 MB 1K-block volume, copy a file of $1 bytes, remount
SH=~/bfsfuzz/bfs_shell.fix6; T=/tmp/b2; mkdir -p $T; cd $T
export ASAN_OPTIONS=detect_leaks=0
for size in "$@"; do
	head -c $size /dev/zero > f
	rm -f v.img; dd if=/dev/zero of=v.img bs=1M count=4 status=none
	$SH --initialize -n v.img b2 "block_size 1024" > /dev/null 2>&1
	printf 'cp :%s/f /myfs/f\nsync\nquit\n' $T | $SH v.img > w.log 2>&1
	err=$(grep -o "No space left on device" w.log | head -1)
	m=$(printf 'quit\n' | $SH v.img 2>&1 | grep -o "volume reports.*")
	echo "size $size: ${err:-ok} | ${m:-counts match}"
done
