/*
 * fsyncerr <dir> [fsync|nocache]: run while the disk under <dir> fails writes (throttled past
 * the AHCI timeout). Writes 4 MiB to <dir>/a and fsync()s it, then writes
 * 4 MiB to <dir>/b and opens it with O_NOCACHE. Prints how long each call
 * took and what it returned.
 */
#include <errno.h>
#include <fcntl.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/time.h>
#include <unistd.h>

#ifndef O_NOCACHE
#	define O_NOCACHE 0x00100000
#endif

static double
now(void)
{
	struct timeval tv;
	gettimeofday(&tv, NULL);
	return tv.tv_sec + tv.tv_usec / 1e6;
}


static int
fill(const char* path)
{
	static char buffer[65536];
	int fd = open(path, O_RDWR | O_CREAT | O_TRUNC, 0644);
	if (fd < 0)
		return -1;
	memset(buffer, 0x5a, sizeof(buffer));
	for (int i = 0; i < 64; i++) {
		if (write(fd, buffer, sizeof(buffer)) != (ssize_t)sizeof(buffer)) {
			printf("write %s: %s\n", path, strerror(errno));
			break;
		}
	}
	return fd;
}


int
main(int argc, char** argv)
{
	char a[1024], b[1024];
	if (argc != 2 && argc != 3)
		return 1;
	snprintf(a, sizeof(a), "%s/a", argv[1]);
	snprintf(b, sizeof(b), "%s/b", argv[1]);

	int mode = argc == 3 ? (strcmp(argv[2], "nocache") == 0 ? 2 : 1) : 3;
	double start = now();
	if ((mode & 1) == 0)
		goto nocache;
	int fd = fill(a);
	printf("wrote a in %.1f s\n", now() - start);
	start = now();
	int status = fsync(fd);
	printf("fsync(a) = %d (%s) after %.1f s\n", status,
		status != 0 ? strerror(errno) : "no error", now() - start);
	fflush(stdout);
	close(fd);
	if ((mode & 2) == 0)
		return 0;

nocache:

	start = now();
	fd = fill(b);
	close(fd);
	printf("wrote b in %.1f s\n", now() - start);
	start = now();
	fd = open(b, O_RDWR | O_NOCACHE);
	printf("open(b, O_NOCACHE) = %d (%s) after %.1f s\n", fd,
		fd < 0 ? strerror(errno) : "no error", now() - start);
	if (fd >= 0)
		close(fd);
	return 0;
}
