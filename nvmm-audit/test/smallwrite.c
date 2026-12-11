/* smallwrite <file> [n] [size] : cost of n appends of size bytes (QEMU's serial
   chardev writes one character per writev()) */
#include <fcntl.h>
#include <stdio.h>
#include <stdlib.h>
#include <time.h>
#include <unistd.h>
#include <sys/uio.h>
static double now(void) { struct timespec t; clock_gettime(CLOCK_MONOTONIC, &t); return t.tv_sec + t.tv_nsec / 1e9; }
int main(int argc, char **argv)
{
	int n = argc > 2 ? atoi(argv[2]) : 100000, size = argc > 3 ? atoi(argv[3]) : 1;
	char buf[4096] = { 'x' };
	int fd = open(argv[1], O_WRONLY | O_CREAT | O_TRUNC, 0644);
	if (fd < 0) { perror("open"); return 1; }
	struct iovec iov = { buf, (size_t)size };
	double s = now();
	for (int i = 0; i < n; i++)
		if (writev(fd, &iov, 1) != size) { perror("writev"); return 1; }
	double t = now() - s;
	printf("%-28s %d x %4d bytes: %.2f us per write\n", argv[1], n, size, t / n * 1e6);
	close(fd);
	return 0;
}
