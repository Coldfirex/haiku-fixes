/*
 * oddhole.c <dir> <block size>: leave only small odd sized holes on a volume,
 * then write one big file into them, and compare it.
 */
#include <errno.h>
#include <fcntl.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

#define SIZE	(20 * 1024 * 1024)

static char buffer[65536];

static void
fill(long offset)
{
	unsigned i;
	for (i = 0; i < sizeof(buffer); i++)
		buffer[i] = (char)(((offset + i) / 512) * 31 + (offset + i) % 251);
}

int
main(int argc, char** argv)
{
	char path[1024], back[65536];
	int bs = atoi(argv[2]), i, n, fd;
	long done = 0, bad = 0, pos;
	for (n = 0; n < 20000; n++) {
		snprintf(path, sizeof(path), "%s/s%d", argv[1], n);
		fd = open(path, O_WRONLY | O_CREAT, 0644);
		if (fd < 0)
			break;
		if (write(fd, buffer, 4 * bs) != 4 * bs) {
			close(fd);
			break;
		}
		close(fd);
	}
	sync();
	for (i = 0; i < n; i += 2) {
		snprintf(path, sizeof(path), "%s/s%d", argv[1], i);
		unlink(path);
	}
	sync();
	snprintf(path, sizeof(path), "%s/big", argv[1]);
	fd = open(path, O_RDWR | O_CREAT, 0644);
	for (; done < SIZE; done += sizeof(buffer)) {
		ssize_t r;
		fill(done);
		errno = 0;
		r = write(fd, buffer, sizeof(buffer));
		if (r != (ssize_t)sizeof(buffer)) {
			printf("write at %ld: %ld, %s\n", done, (long)r,
				strerror(errno));
			break;
		}
	}
	printf("%d small files, big file: %ld of %d bytes written\n", n, done,
		SIZE);
	if (fsync(fd) != 0)
		printf("fsync: %s\n", strerror(errno));
	for (pos = 0; pos < done; pos += sizeof(buffer)) {
		fill(pos);
		if (pread(fd, back, sizeof(back), pos) != (ssize_t)sizeof(back)
			|| memcmp(back, buffer, sizeof(back)) != 0)
			bad++;
	}
	printf("64 KiB pieces that differ: %ld\n", bad);
	return done < SIZE || bad != 0;
}
