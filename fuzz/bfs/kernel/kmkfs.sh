# kmkfs.sh (on the VM): mkfs -t bfs on 64 MB file images, every block size,
# with and without noindex; use, query, checkfs, remount, compare.
# Tracker opens new volumes, so unmounting may need a few tries.
um() { for t in 1 2 3 4 5 6 7 8 9 10; do unmount /mnt/mk 2>/dev/null && return 0; sleep 1; done; echo "UNMOUNT FAILED"; return 1; }
cd ~/bfsk || exit 1; mkdir -p mk; cd mk
dd if=/dev/urandom of=data bs=1k count=300 2>/dev/null
mkdir -p /mnt/mk
for bs in 1024 2048 4096 8192; do for opt in "" "; noindex"; do
	echo "== mkfs bs $bs${opt:+ noindex}"
	rm -f v.img; dd if=/dev/zero of=v.img bs=1M count=64 2>/dev/null
	printf 'yes\nyes\n' | mkfs -t bfs -o "block_size $bs$opt" v.img mk$bs 2>&1 | tail -n 1
	dev=$(diskimage register v.img | grep -o "/dev/disk/virtual/files/[0-9]*/raw")
	if mount -t bfs $dev /mnt/mk; then
		echo mounted
		cp data /mnt/mk/f && mkdir /mnt/mk/d && cp data /mnt/mk/d/g && sync
		mkindex -d /mnt/mk -t string mkidx 2>&1 | tail -n 1
		echo "query: $(query -v /mnt/mk 'name==g')"
		checkfs -c /mnt/mk 2>&1 | tail -n 2
		um
		mount -t bfs $dev /mnt/mk && cmp data /mnt/mk/d/g && echo "remount ok"
		um
	else
		echo "MOUNT FAILED"
	fi
	diskimage unregister $dev
done; done
rm -f v.img data
echo "kmkfs done"
