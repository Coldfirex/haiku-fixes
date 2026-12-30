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
