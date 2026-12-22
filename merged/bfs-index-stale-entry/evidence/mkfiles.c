/* mkfiles <dir> <n>: n small files (0-99 bytes) in subdirectories of 1000. */
#include <fcntl.h>
#include <stdio.h>
#include <stdlib.h>
#include <sys/stat.h>
#include <unistd.h>

int
main(int argc, char** argv)
{
	if (argc != 3)
		return 1;
	long n = atol(argv[2]);
	char path[1024], data[100];
	for (int i = 0; i < 100; i++)
		data[i] = 'a' + i % 26;
	for (long i = 0; i < n; i++) {
		if (i % 1000 == 0) {
			snprintf(path, sizeof(path), "%s/d%ld", argv[1], i / 1000);
			if (mkdir(path, 0755) != 0) {
				perror(path);
				return 1;
			}
		}
		snprintf(path, sizeof(path), "%s/d%ld/f%ld", argv[1], i / 1000, i);
		int fd = open(path, O_WRONLY | O_CREAT | O_TRUNC, 0644);
		if (fd < 0 || write(fd, data, i % 100) != i % 100 || close(fd) != 0) {
			perror(path);
			return 1;
		}
	}
	return 0;
}
