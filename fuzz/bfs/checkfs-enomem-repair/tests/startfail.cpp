// startfail <directory>: start a check with a bad buffer; it must fail and leave nothing behind
#include <errno.h>
#include <fcntl.h>
#include <stdio.h>
#include <string.h>
#include <sys/ioctl.h>
#include <StorageDefs.h>
#include <SupportDefs.h>
#include "bfs_control.h"
int main(int argc, char** argv)
{
	int fd = open(argv[1], O_RDONLY);
	if (fd < 0) { perror("open"); return 1; }
	int r = ioctl(fd, BFS_IOCTL_START_CHECKING, (void*)0x10, sizeof(check_control));
	printf("start with a bad buffer: %d, %s\n", r, strerror(errno));
	return 0;
}
