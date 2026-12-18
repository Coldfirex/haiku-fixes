/* ncopen <file>: open <file> with O_NOCACHE (as mounting a disk image does) and report when it returns. */
#include <errno.h>
#include <fcntl.h>
#include <stdio.h>
#include <string.h>
#include <sys/time.h>
#include <unistd.h>

int
main(int argc, char** argv)
{
	struct timeval a, b;
	if (argc != 2)
		return 2;
	gettimeofday(&a, NULL);
	int fd = open(argv[1], O_RDWR | O_NOCACHE);
	gettimeofday(&b, NULL);
	printf("open(O_NOCACHE) = %d (%s) after %.1f s\n", fd, fd < 0 ? strerror(errno) : "no error",
		(b.tv_sec - a.tv_sec) + (b.tv_usec - a.tv_usec) / 1e6);
	return fd < 0;
}
