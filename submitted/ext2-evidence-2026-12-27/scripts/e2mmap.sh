#!/bin/sh
# e2mmap.sh <label>: change a hole and the block after it through a mapping; grow a file that ends in a hole. Images in /boot/home/e2 only.
L=$1; D=/boot/home/e2; M=$D/mnt; mkdir -p $D $M; OK=0; WRONG=0
res() { [ "$2" = "$3" ] && { rv=CORRECT; OK=$((OK+1)); } || { rv=WRONG; WRONG=$((WRONG+1)); }; echo "RESULT $L $1: got $2, expected $3: $rv"; }
um() { for um_i in 1 2 3 4 5 6; do unmount $M && return 0; sleep 1; done; return 1; }
rd() { dd if=$M/s bs=1 skip=$1 count=7 2>/dev/null | tr '\0' '0'; }
lost() { cat /var/log/syslog.old /var/log/syslog 2>/dev/null | grep -a -c "changes in a hole at"; }
cat > $D/mm.c <<'C'
#include <errno.h>
#include <fcntl.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/mman.h>
#include <unistd.h>
int main(int argc, char** argv)
{
	int fd = open(argv[1], O_RDWR);
	if (fd < 0) { perror("open"); return 1; }
	if (argc > 3) {
		/* uncached write of argv[3] bytes at argv[2] */
		static char data[8192];
		int d = open(argv[1], O_RDWR | O_NOCACHE);
		memset(data, 'N', sizeof(data));
		ssize_t w = pwrite(d, data, atol(argv[3]), atol(argv[2]));
		printf("%s", w == atol(argv[3]) ? "done" : "refused");
		close(d);
		return 0;
	}
	if (argc > 2) {
		int r = ftruncate(fd, atol(argv[2]));
		printf("%s", r == 0 ? "done" : "refused");
		return 0;
	}
	char* p = (char*)mmap(NULL, 81924, PROT_READ | PROT_WRITE, MAP_SHARED, fd, 0);
	if (p == MAP_FAILED) { perror("mmap"); return 1; }
	memcpy(p + 77824, "HOLEDAT", 7);
	memcpy(p + 81920, "MAP", 3);
	int r = msync(p, 81924, MS_SYNC);
	int s = fsync(fd);
	int u = fsync(fd);
	printf("msync %d fsync %d fsync %d", r, s, u);
	munmap(p, 81924);
	close(fd);
	return 0;
}
C
gcc -x c++ -o $D/mm $D/mm.c || { echo COMPILE FAILED; exit 1; }
(cd $D && tar xzf ~/jr/hole.tgz) || exit 1
echo "--- mmap"; mount -t ext2 $D/hole.img $M || { echo MOUNT FAILED; exit 1; }
b=$(lost); m="$($D/mm $M/s)"; echo "$m"; res "fsync after changes in a hole" "$(echo "$m" | sed "s,.* fsync \(.*\) fsync,\1,")" "-1 0"; sync; sleep 5; a=$(lost); echo "syslog lines about lost changes: $b before, $a after"; res "hole was hit" "$([ "$a" -gt "$b" ] && echo yes || echo no)" yes
sleep 20; res "no more tries after 20 s" "$(lost)" "$a"
( dd if=/dev/zero of=$M/other bs=65536 count=64 2>/dev/null; sync ) & p=$!; i=0; while kill -0 $p 2>/dev/null && [ $i -lt 30 ]; do sleep 1; i=$((i+1)); done; res "another file written" "$(kill -0 $p 2>/dev/null && echo no || echo yes)" yes
um || { echo UNMOUNT FAILED; exit 1; }; mount -t ext2 $D/hole.img $M || { echo MOUNT FAILED; exit 1; }
res "block after the hole after remount" "$(dd if=$M/s bs=1 skip=81920 count=3 2>/dev/null)" MAP; res "hole after remount" "$(rd 77824)" 0000000
res "cut inside the hole" "$($D/mm $M/s 45000)" done; res "grow it from there" "$($D/mm $M/s 50000)" refused; res "size after it" "$(stat -c %s $M/s)" 45000
res "uncached write after it, same block" "$($D/mm $M/s 45000 50)" refused; res "size after that" "$(stat -c %s $M/s)" 45000
res "cut at the end of a block in the hole" "$($D/mm $M/s 40960)" done
head -c 8192 /dev/zero | tr '\0' 'B' >> $M/s; sync; sleep 2; echo "extents after appending to a hole:"; ls -ls $M/s
um || { echo UNMOUNT FAILED; exit 1; }; mount -t ext2 $D/hole.img $M || { echo MOUNT FAILED; exit 1; }
res "data appended after the hole, after remount" "$(tail -c 8192 $M/s | tr -d -c B | wc -c | tr -d ' ')" 8192; res "hole before it" "$(rd 40953)" 0000000; res "size" "$(stat -c %s $M/s)" 49152
um; gzip -1 -c $D/hole.img > ~/jr/e2after-mmap.gz; rm -f $D/hole.img; echo "SUMMARY $L: correct $OK, wrong $WRONG"; echo CKU2-END
