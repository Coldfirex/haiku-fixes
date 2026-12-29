#include <errno.h>
#include <fcntl.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <unistd.h>
static void st(int fd, const char* w) { struct stat s; fstat(fd, &s); printf("  %s: size %ld blocks %ld\n", w, (long)s.st_size, (long)s.st_blocks); }
int main(int argc, char** argv)
{
	static long n[] = { 100, 3000, 4096, 40000, 65536, 65537, 100000, 200000 };
	char p[500]; int i; char* b = malloc(300000), *c = malloc(300000); memset(b, 'x', 300000);
	for (i = 0; i < 8; i++) {
		int fd; long r; snprintf(p, 500, "%s/t%d", argv[1], i);
		fd = open(p, O_RDWR | O_CREAT | O_TRUNC, 0644);
		errno = 0; r = pwrite(fd, b, n[i], 0); printf("write %ld at 0: %ld errno %d %s\n", n[i], r, errno, strerror(errno)); st(fd, "after");
		errno = 0; r = fsync(fd); printf("  fsync %ld errno %d\n", r, errno); st(fd, "synced");
		memset(c, 0, 300000); r = pread(fd, c, 300000, 0); printf("  read %ld same %d\n", r, r == n[i] && memcmp(b, c, n[i]) == 0);
		close(fd);
	}
	return 0;
}
