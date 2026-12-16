/* cold.c make <dir> <files>; cold.c test <dir> <files> <chunk>: after a remount, write() straight from mapped files whose pages are not
   loaded yet into new files, and compare afterwards. cold.c check <dir> <files>: compare the copies again (after another remount) */
#include <errno.h>
#include <fcntl.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/mman.h>
#include <unistd.h>
#define SIZE (1048576 + 777)
static unsigned char b[SIZE], x[SIZE];
static void fill(int f) { unsigned s = f * 7919 + 1; size_t i; for (i = 0; i < SIZE; i++) { s = s * 1103515245 + 12345; x[i] = (s >> 16) | 1; } } /* never 0 */
int main(int c, char **v)
{
	int i, n = atoi(v[3]), shortw = 0, err = 0, wrong = 0; char p[1024], q[1024];
	for (i = 0; i < n; i++) {
		int fd, o; size_t off = 0, k, bad = 0, zero = 0; fill(i); sprintf(p, "%s/src%d", v[2], i); sprintf(q, "%s/dst%d", v[2], i);
		if (!strcmp(v[1], "make")) { fd = open(p, O_CREAT | O_TRUNC | O_WRONLY, 0644); if (write(fd, x, SIZE) != SIZE) { perror("make"); return 2; } close(fd); continue; }
		if (!strcmp(v[1], "test")) { size_t chunk = atoi(v[4]); unsigned char *m; fd = open(p, O_RDONLY); o = open(q, O_CREAT | O_TRUNC | O_RDWR, 0644);
			m = mmap(NULL, SIZE, PROT_READ, MAP_PRIVATE, fd, 0); if (m == MAP_FAILED) { perror("mmap"); return 2; }
			while (off < SIZE) { size_t w = SIZE - off < chunk ? SIZE - off : chunk; ssize_t r = write(o, m + off, w);
				if (r < 0) { if (err++ < 3) printf("file %d offset %zu: write failed: %s\n", i, off, strerror(errno)); if (pwrite(o, m + off, w, off) != (ssize_t)w) break; lseek(o, off + w, SEEK_SET); off += w; continue; }
				if (r != (ssize_t)w && shortw++ < 3) printf("file %d offset %zu: %zd of %zu bytes written\n", i, off, r, w); off += r; if (r == 0) break; }
			munmap(m, SIZE); close(fd); close(o); }
		fd = open(q, O_RDONLY); memset(b, 0, SIZE); if (read(fd, b, SIZE) != SIZE) printf("file %d: short read\n", i); close(fd);
		for (k = 0; k < SIZE; k++) if (b[k] != x[k]) { bad++; zero += b[k] == 0; }
		if (bad && wrong++ < 3) printf("file %d: %zu wrong bytes, %zu of them 0\n", i, bad, zero);
	}
	printf("%s %s: %d files, %d short writes, %d failed writes, %d FILES WITH WRONG CONTENTS\n", v[1], c > 4 ? v[4] : "", n, shortw, err, wrong); return 0;
}
