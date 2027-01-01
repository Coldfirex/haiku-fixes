#!/bin/bash
# stress.sh SECONDS [SWAP_MB]: attrstress without and with nearly all memory in use, then checkfs. Log: ~/at/stress.log
W=~/at; D=$W/s; S=${1:-240}; rm -rf $W/s; mkdir -p $D; exec > $W/stress.log 2>&1
echo "bfs $(md5sum < /boot/system/add-ons/kernel/file_systems/bfs | cut -c1-8)"
echo "== normal memory"; sync; $W/attrstress $D $S 6 16; echo "exit $?"
echo "== low memory"; $W/memhog 3 $((S+25)) ${2:-250} > $W/hog.out 2>&1 & sleep 12; sync; $W/attrstress $D $S 6 16; echo "exit $?"; wait; cat $W/hog.out
echo "$(date +%T) removing the files"; rm -rf $W/s; echo "$(date +%T) sync"; sync; echo "$(date +%T) checkfs"; checkfs -c /boot > $W/ck2.txt 2>&1; c=$?; tr '\r' '\n' < $W/ck2.txt | grep -vE '^ *$|nodes processed'; echo "$(date +%T) checkfs exit $c"
cat > $W/attrfull.c <<'EOC'
/* attrfull DIR ROUNDS: fill a small volume with large attributes until it is
   full, check what can be read back, remove half of the files, again. C89. */
#include <errno.h>
#include <fcntl.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include <fs_attr.h>
#include <TypeConstants.h>
#define FILES 400
static unsigned char buf[262144], back[262144];
static unsigned char pat(int f, long p) { return (unsigned char)(1 + (f * 7 + p / 512) % 250); }
int main(int argc, char** argv)
{
	int rounds = atoi(argv[2]), r, f, fd, bad = 0, full = 0, shortw = 0, made = 0;
	char name[512];
	struct attr_info info;
	srand(7);
	for (r = 0; r < rounds; r++) {
		int stop = 0;
		for (f = 0; f < FILES && stop < 12; f++) {
			long want = 5000 + (long)(rand() % 2000) * 1000, pos = 0, i, n, got;
			sprintf(name, "%s/f%d", argv[1], f);
			if (access(name, F_OK) == 0)
				continue;
			fd = open(name, O_CREAT | O_RDWR, 0644);
			if (fd < 0) { stop++; full++; continue; }
			made++;
			while (pos < want) {
				n = 1 + rand() % (long)sizeof(buf);
				if (pos == 0 && n < 4096) n = 4096;	/* a first part that fits into the inode is lost later: another bug */
				if (n > want - pos) n = want - pos;
				for (i = 0; i < n; i++) buf[i] = pat(f, pos + i);
				errno = 0;
				got = fs_write_attr(fd, "big", B_RAW_TYPE, pos, buf, n);
				if (got < 0) {
					if (errno != ENOSPC) { printf("BAD errno %s\n", strerror(errno)); bad++; }
					full++; stop++; break;
				}
				pos += got;
				if (got < n) { shortw++; stop++; break; }
			}
			if (fs_stat_attr(fd, "big", &info) == 0) {
				long size = (long)info.size, at = 0;
				if (size < pos) { printf("BAD size %ld written %ld\n", size, pos); bad++; }
				while (at < size) {
					n = size - at; if (n > (long)sizeof(back)) n = sizeof(back);
					got = fs_read_attr(fd, "big", B_RAW_TYPE, at, back, n);
					if (got <= 0) { printf("BAD read %ld at %ld of %ld\n", got, at, size); bad++; break; }
					for (i = 0; i < got; i++)
						if (back[i] != (at + i < pos ? pat(f, at + i) : 0)) {
							printf("BAD byte file %d at %ld, written %ld size %ld\n", f, at + i, pos, size);
							bad++; break;
						}
					at += got;
				}
			} else if (pos > 0) { printf("BAD attribute gone, written %ld\n", pos); bad++; }
			close(fd);
		}
		for (f = r % 2; f < FILES; f += 2) { sprintf(name, "%s/f%d", argv[1], f); unlink(name); }
	}
	printf("ATTRFULL rounds %d files %d full %d short %d bad %d\n", rounds, made, full, shortw, bad);
	return bad != 0;
}
EOC
echo "== full volume"; sync; [ -x $W/attrfull ] || gcc -O2 -o $W/attrfull $W/attrfull.c 2>&1 || gcc-x86 -O2 -o $W/attrfull $W/attrfull.c 2>&1
rm -f $W/full.img; dd if=/dev/zero of=$W/full.img bs=1048576 count=96 2>/dev/null; mkfs -q -t bfs $W/full.img attrfull 2>&1 | tail -n 2; mkdir -p $W/mnt; mount -t bfs $W/full.img $W/mnt; echo "mount $?"
if df $W/mnt | grep -q full.img; then $W/attrfull $W/mnt 20; echo "exit $?"; df $W/mnt | tail -n 9; sync; checkfs -c $W/mnt > $W/ck3.txt 2>&1; c=$?; tr "\r" "\n" < $W/ck3.txt | grep -vE "^ *$|nodes processed"; echo "checkfs full volume exit $c"; unmount $W/mnt; : > $W/full.img; sync; else echo "FULL NOT MOUNTED"; fi; rm -f $W/full.img
echo AT-END
