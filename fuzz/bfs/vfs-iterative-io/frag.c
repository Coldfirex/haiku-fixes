/*
 * frag.c <dir> <extents>: make a file of <extents> separate 4 KiB runs in
 * <dir> (append, close, then a 4 KiB filler file in between), rewrite it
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
	if (argc != 3) {
		fprintf(stderr, "usage: %s <dir> <extents>\n", argv[0]);
		return 2;
	}
	int extents = atoi(argv[2]);
	char path[1024], buffer[4096];
	memset(buffer, 'x', sizeof(buffer));

	snprintf(path, sizeof(path), "%s/target", argv[1]);
	unlink(path);
	for (int i = 0; i < extents; i++) {
		int fd = open(path, O_WRONLY | O_CREAT | O_APPEND, 0644);
		if (fd < 0 || write(fd, buffer, sizeof(buffer)) != sizeof(buffer)) {
			perror("append");
			return 1;
		}
		fsync(fd);
		close(fd);

		char filler[1100];
		snprintf(filler, sizeof(filler), "%s/filler%d", argv[1], i);
		fd = open(filler, O_WRONLY | O_CREAT | O_TRUNC, 0644);
		if (fd < 0 || write(fd, buffer, sizeof(buffer)) != sizeof(buffer)) {
			perror("filler");
			return 1;
		}
		fsync(fd);
		close(fd);
	}

	int fd = open(path, O_RDWR);
	if (fd < 0) {
		perror("open");
		return 1;
	}
	memset(buffer, 'y', sizeof(buffer));
	for (int i = 0; i < extents; i++) {
		if (pwrite(fd, buffer, sizeof(buffer), (off_t)i * sizeof(buffer))
				!= sizeof(buffer)) {
			perror("rewrite");
			return 1;
		}
	}
	printf("fsync of %d x 4 KiB ... ", extents);
	fflush(stdout);
	int result = fsync(fd);
	printf("%s\n", result == 0 ? "ok" : strerror(errno));
	close(fd);
	return result == 0 ? 0 : 1;
}
