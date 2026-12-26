#!/bin/bash
# grow-test.sh <dir> <label>: PR 3 (bfs-no-early-block-reuse) grow test on a test VM.
# For block sizes 1024, 2048 and 4096: make a 64 MiB (4 KiB: 128 MiB) BFS image, extend the image file
# to 512 MiB, mount it (the file disk device then has the new size), write and delete
# files, grow the mounted volume with BFS_IOCTL_RESIZE so that it gets new allocation
# groups, then write and delete files in the new groups several times. Checks: grow
# status, checkfs -c while mounted and after a remount, used blocks back to the level
# right after the grow, and no "could not free"/panic lines in the syslog.
W=${1:-/boot/home/i1448}; LABEL=${2:-test}; M=/growtest; IMG=$W/g.img; L=~/grow.log
exec > $L 2>&1
echo "grow test $LABEL $(date +%T)"
echo "kernel $(md5sum < /boot/system/kernel_x86 | cut -c1-8) bfs $(md5sum < /boot/system/add-ons/kernel/file_systems/bfs | cut -c1-8)"
mkdir -p $W $M
cat > $W/growfs.c <<'EOF'
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <fcntl.h>
#include <unistd.h>
#include <errno.h>
#include <sys/ioctl.h>
#define BFS_IOCTL_RESIZE 14205
int main(int argc, char** argv)
{
	unsigned long long size;
	int fd, r;
	if (argc != 3)
		return 2;
	size = strtoull(argv[2], NULL, 10);
	fd = open(argv[1], O_RDONLY);
	if (fd < 0) { perror("open"); return 1; }
	r = ioctl(fd, BFS_IOCTL_RESIZE, &size, sizeof(size));
	printf("resize to %llu: %d (%s)\n", size, r, r < 0 ? strerror(errno) : "ok");
	close(fd);
	return r < 0 ? 1 : 0;
}
EOF
gcc -o $W/growfs $W/growfs.c || { echo "COMPILE FAILED"; echo GROW-END; exit 1; }
p0=$(grep -ciE 'PANIC|could not free|ApplyPendingFrees|not allocated|already set' /var/log/syslog)
used() { df $M | sed -n "s/.*Used Blocks:.*(\([0-9]*\) blocks)/\1/p"; }
fs() { df $M | sed -n "s/.*Total Blocks:.*(\([0-9]*\) blocks)/\1/p"; }
writeset() { # $1 = prefix, $2 = count, $3 = KiB each
	local i; for i in $(seq 1 $2); do dd if=/dev/zero of=$M/$1$i bs=1k count=$(( $3 + i % 7 * 13 )) 2>/dev/null || { echo "  write $1$i failed"; break; }; done
}
chk() { local c cs; c=$(checkfs -c $M 2>&1); cs=$?; echo "  checkfs -c ($1): exit $cs"; echo "$c" | grep -vE '^\s*$' | sed 's/^/     /'; }
bad=0
for bs in 1024 2048 4096; do
	echo "== block size $bs"
	rm -f $IMG
	start=64; [ $bs = 4096 ] && start=128	# 4 KiB: 64 MiB would get a 512-block journal, which cannot grow
	dd if=/dev/zero of=$IMG bs=1M count=$start 2>/dev/null
	mkfs -t bfs -q -o "block_size $bs" $IMG grow || { echo "mkfs failed"; bad=1; break; }
	dd if=/dev/zero of=$IMG bs=1M count=0 seek=512 2>/dev/null
	echo "  image $(ls -l $IMG | awk '{print $5}') bytes"
	mount -t bfs $IMG $M || { echo "mount failed"; bad=1; break; }
	echo "  before: fs $(fs) blocks, used $(used)"
	# fill most of the old groups, then free every other file (pending frees)
	writeset a 50 800; for i in $(seq 1 2 50); do rm -f $M/a$i; done
	$W/growfs $M $((512 * 1024 * 1024)) || bad=1
	sync; sleep 2
	echo "  after grow: fs $(fs) blocks, used $(used)"
	u0=$(used)
	for r in 1 2 3; do
		# into the new groups: about 300 MiB, delete half, then all
		writeset b 150 2000
		for i in $(seq 1 2 150); do rm -f $M/b$i; done
		writeset c 40 1500
		rm -f $M/b* $M/c*; sync
		echo "  round $r: used $(used) (after grow $u0)"
	done
	chk mounted
	unmount $M || { echo "  unmount failed"; bad=1; }
	diskimage unregister $IMG > /dev/null 2>&1
	mount -t bfs $IMG $M || { echo "  remount failed"; bad=1; break; }
	echo "  remount: fs $(fs) blocks, used $(used) (after grow $u0)"
	[ "$(used)" = "$u0" ] || echo "  USED DIFFERS by $(( $(used) - u0 )) blocks"
	chk remounted
	rm -f $M/a*; sync
	unmount $M; diskimage unregister $IMG > /dev/null 2>&1
done
echo "syslog lines (panic/could not free/...): $(( $(grep -ciE 'PANIC|could not free|ApplyPendingFrees|not allocated|already set' /var/log/syslog) - p0 ))"
grep -iE 'PANIC|could not free|ApplyPendingFrees|bfs.*grow|resize' /var/log/syslog | tail -8
rm -f $IMG
echo "bad=$bad"
echo GROW-END
