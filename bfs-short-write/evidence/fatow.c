/* fatow.c <dir> <rounds>: overwrite benchmark for writes that end before EOF.
 * Creates a 64 MiB file, then times 20000 pwrite()s of 4 KiB at random
 * 4 KiB-aligned offsets inside it (no growth), and 20000 1-byte pwrite()s at
 * offset 0. Prints the elapsed time of each pass per round, and checks the
 * size stays 64 MiB.
 */
#include <fcntl.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <sys/time.h>
#include <unistd.h>

#define MB (1024 * 1024)
#define FILE_SIZE (64 * MB)
#define COUNT 20000

static double
now(void)
{
	struct timeval tv;
	gettimeofday(&tv, NULL);
	return tv.tv_sec + tv.tv_usec / 1e6;
}

int
main(int argc, char** argv)
{
	char path[1024];
	if (argc < 3)
		return 2;
	int rounds = atoi(argv[2]);
	snprintf(path, sizeof(path), "%s/ow", argv[1]);
	int fd = open(path, O_CREAT | O_TRUNC | O_RDWR, 0644);
	char* buf = malloc(MB);
	memset(buf, 0x55, MB);
	for (int i = 0; i < FILE_SIZE / MB; i++)
		if (write(fd, buf, MB) != MB)
			return 1;
	fsync(fd);
	srand(1);
	for (int r = 1; r <= rounds; r++) {
		double t0 = now();
		for (int i = 0; i < COUNT; i++) {
			off_t pos = (off_t)(rand() % (FILE_SIZE / 4096)) * 4096;
			if (pwrite(fd, buf, 4096, pos) != 4096)
				return 1;
		}
		double t1 = now();
		for (int i = 0; i < COUNT; i++)
			if (pwrite(fd, buf, 1, 0) != 1)
				return 1;
		double t2 = now();
		fsync(fd);
		struct stat st;
		fstat(fd, &st);
		printf("OW round %d: %d random 4 KiB overwrites %.3f s, %d 1-byte "
			"overwrites at 0 %.3f s, size %lld %s\n", r, COUNT, t1 - t0, COUNT,
			t2 - t1, (long long)st.st_size,
			st.st_size == FILE_SIZE ? "OK" : "WRONG");
	}
	close(fd);
	unlink(path);
	printf("FATOW-END\n");
	return 0;
}
