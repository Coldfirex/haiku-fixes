/*
 * tuntest: what happens to a thread using /dev/tun/N when the interface
 * is deleted under it.
 *   tuntest read  /dev/tun/0    blocks in read()
 *   tuntest poll  /dev/tun/0    blocks in poll(POLLIN)
 *   tuntest write /dev/tun/0    writes IPv4 packets in a loop
 *   tuntest hold  /dev/tun/0 N  keeps it open N seconds, then uses it
 * Prints the result and how long the call took, so a hang shows up as
 * the caller's timeout.
 */
#include <errno.h>
#include <fcntl.h>
#include <poll.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/time.h>
#include <unistd.h>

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
	if (argc < 3) {
		fprintf(stderr, "usage: tuntest read|poll|write|hold dev [s]\n");
		return 2;
	}
	int fd = open(argv[2], O_RDWR);
	if (fd < 0) {
		printf("open: %s\n", strerror(errno));
		return 1;
	}
	printf("%s: opened, fd %d\n", argv[1], fd);
	fflush(stdout);
	double start = now();

	if (strcmp(argv[1], "read") == 0) {
		char buffer[2048];
		ssize_t n = read(fd, buffer, sizeof(buffer));
		printf("read: %zd (%s) after %.2f s\n", n,
			n < 0 ? strerror(errno) : "ok", now() - start);
	} else if (strcmp(argv[1], "poll") == 0) {
		struct pollfd p = { fd, POLLIN, 0 };
		int n = poll(&p, 1, 30000);
		printf("poll: %d revents 0x%x after %.2f s\n", n, p.revents,
			now() - start);
		char buffer[2048];
		ssize_t r = read(fd, buffer, sizeof(buffer));
		printf("read after poll: %zd (%s)\n", r,
			r < 0 ? strerror(errno) : "ok");
	} else if (strcmp(argv[1], "write") == 0) {
		/* minimal IPv4 header, UDP, to an address nobody has */
		unsigned char packet[28] = { 0x45, 0, 0, 28, 0, 0, 0, 0, 64, 17,
			0, 0, 10, 98, 0, 2, 10, 98, 0, 3 };
		long count = 0;
		ssize_t n;
		while ((n = write(fd, packet, sizeof(packet))) > 0
				|| (n < 0 && errno == ENOBUFS)) {
			count++;
			if (now() - start > 30)
				break;
		}
		printf("write: stopped after %ld writes: %zd (%s) after %.2f s\n",
			count, n, n < 0 ? strerror(errno) : "ok", now() - start);
	} else if (strcmp(argv[1], "hold") == 0) {
		sleep(argc > 3 ? atoi(argv[3]) : 5);
		char buffer[16];
		struct pollfd p = { fd, POLLIN, 0 };
		int pn = poll(&p, 1, 0);
		printf("hold: poll %d revents 0x%x\n", pn, p.revents);
		ssize_t n = write(fd, buffer, 1);
		printf("hold: write %zd (%s)\n", n, n < 0 ? strerror(errno) : "ok");
	}
	int c = close(fd);
	printf("close: %d (%s)\n", c, c < 0 ? strerror(errno) : "ok");
	return 0;
}
