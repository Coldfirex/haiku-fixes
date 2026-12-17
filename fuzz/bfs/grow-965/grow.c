#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <errno.h>
#include <fcntl.h>
#include <unistd.h>
#include <sys/ioctl.h>
int main(int argc, char** argv)
{
	unsigned long long size = strtoull(argv[2], NULL, 10);
	int fd = open(argv[1], O_RDONLY);
	if (fd < 0 || ioctl(fd, 14205 /* BFS_IOCTL_RESIZE */, &size, sizeof(size)) != 0) {
		printf("grow: %s\n", strerror(errno));
		return 1;
	}
	printf("grown to %llu\n", size);
	return 0;
}
