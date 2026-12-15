/*
 * frag.c <dir> <extents> [chunk]: make a file of <extents> separate runs of
 * <chunk> bytes (default 4096) in <dir> (append, close, then a filler file
 * of the same size in between), rewrite it
 * all through the file cache and fsync() it. On a BFS volume in a disk
 * image file, the write-back walks one file vec per run.
 */
#include <errno.h>
#include <fcntl.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

int
main(int argc, char** argv)
{
	int extents, fd, i, result;
	size_t chunk = 4096;
	char path[1024], filler[1100], buffer[4096];

	if (argc != 3 && argc != 4) {
		fprintf(stderr, "usage: %s <dir> <extents> [chunk]\n", argv[0]);
		return 2;
	}

	extents = atoi(argv[2]);
	if (argc == 4)
		chunk = (size_t)atoi(argv[3]);
	if (chunk == 0 || chunk > sizeof(buffer)) {
		fprintf(stderr, "chunk must be 1..%d\n", (int)sizeof(buffer));
		return 2;
	}
	memset(buffer, 'x', sizeof(buffer));

	snprintf(path, sizeof(path), "%s/target", argv[1]);
	unlink(path);
	for (i = 0; i < extents; i++) {
		fd = open(path, O_WRONLY | O_CREAT | O_APPEND, 0644);
		if (fd < 0 || write(fd, buffer, chunk) != (ssize_t)chunk) {
			perror("append");
			return 1;
		}
		fsync(fd);
		close(fd);

		snprintf(filler, sizeof(filler), "%s/filler%d", argv[1], i);
		fd = open(filler, O_WRONLY | O_CREAT | O_TRUNC, 0644);
		if (fd < 0 || write(fd, buffer, chunk) != (ssize_t)chunk) {
			perror("filler");
			return 1;
		}
		fsync(fd);
		close(fd);
	}

	fd = open(path, O_RDWR);
	if (fd < 0) {
		perror("open");
		return 1;
	}
	memset(buffer, 'y', sizeof(buffer));
	for (i = 0; i < extents; i++) {
		if (pwrite(fd, buffer, chunk, (off_t)i * chunk)
				!= (ssize_t)chunk) {
			perror("rewrite");
			return 1;
		}
	}
	printf("fsync of %d x %d bytes ... ", extents, (int)chunk);
	fflush(stdout);
	result = fsync(fd);
	printf("%s\n", result == 0 ? "ok" : strerror(errno));
	close(fd);
	return result == 0 ? 0 : 1;
}
