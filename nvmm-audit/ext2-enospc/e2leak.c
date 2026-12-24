/*
 * Copyright 2026, Alan Shearer, EMAIL.
 * All rights reserved. Distributed under the terms of the MIT License.
 *
 * bfsleak <dir>: a file that grows must never show data it was not given.
 * Fills the volume's free space with 0x02, deletes that file, then:
 *  A) 20 x write() of 512 KiB from a buffer whose second half is unmapped
 *  B) 10 x ftruncate() to 256 MiB under a 20 ms interval timer
 *  C) 10 x write() of 256 MiB under a 20 ms interval timer
 * After each: the size must match what the call reported, and no byte
 * of the file may be 0x02. Prints one line per step and a summary.
 */
#include <errno.h>
#include <fcntl.h>
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/mman.h>
#include <sys/stat.h>
#include <sys/time.h>
#include <unistd.h>

static int sBad = 0;

static void handler(int sig) { (void)sig; }

static void
timer_on(int on)
{
	struct itimerval t;
	memset(&t, 0, sizeof(t));
	if (on) {
		t.it_interval.tv_usec = 20000;
		t.it_value.tv_usec = 20000;
	}
	setitimer(ITIMER_REAL, &t, NULL);
}

/* counts 0x02 bytes in the file and, if want >= 0, bytes != want */
static long long
scan(const char* path, off_t* size, int want, long long* other)
{
	static unsigned char buf[1 << 20];
	struct stat st;
	long long leaked = 0;
	ssize_t n;
	int fd = open(path, O_RDONLY);
	*other = 0;
	if (fd < 0 || fstat(fd, &st) != 0) {
		perror(path);
		exit(2);
	}
	*size = st.st_size;
	while ((n = read(fd, buf, sizeof(buf))) > 0) {
		ssize_t i;
		for (i = 0; i < n; i++) {
			if (buf[i] == 0x02)
				leaked++;
			else if (want >= 0 && buf[i] != want)
				(*other)++;
		}
	}
	close(fd);
	return leaked;
}

static void
fill(const char* dir)
{
	char path[1024];
	static unsigned char buf[1 << 20];
	long long total = 0;
	int fd;
	snprintf(path, sizeof(path), "%s/fill", dir);
	memset(buf, 0x02, sizeof(buf));
	fd = open(path, O_WRONLY | O_CREAT | O_TRUNC, 0644);
	if (fd < 0) {
		perror("fill");
		exit(2);
	}
	for (;;) {
		ssize_t n = write(fd, buf, sizeof(buf));
		if (n <= 0)
			break;
		total += n;
		if ((total & ((64 << 20) - 1)) == 0)
			printf("fill: %lld MiB\n", total >> 20);
	}
	fsync(fd);
	close(fd);
	unlink(path);
	sync();
	printf("fill: %lld MiB of 0x02 written and deleted\n", total >> 20);
}

static void
check(const char* what, int i, const char* path, off_t expected, int want,
	long long ret, int err)
{
	off_t size;
	long long other;
	long long leaked = scan(path, &size, want, &other);
	int bad = size != expected || leaked != 0 || other != 0;
	if (bad)
		sBad++;
	printf("%s %2d: ret %lld (%s), size %lld (want %lld), 0x02 bytes %lld,"
		" other bytes %lld%s\n", what, i, ret, err ? strerror(err) : "ok",
		(long long)size, (long long)expected, leaked, other,
		bad ? "  BAD" : "");
	fflush(stdout);
}

int
main(int argc, char** argv)
{
	char path[1024];
	struct sigaction sa;
	unsigned char* map;
	unsigned char* big;
	int i;

	if (argc != 2) {
		fprintf(stderr, "usage: bfsleak <dir on the test volume>\n");
		return 2;
	setvbuf(stdout, NULL, _IONBF, 0);
	}
	memset(&sa, 0, sizeof(sa));
	sa.sa_handler = handler;	/* no SA_RESTART */
	sigaction(SIGALRM, &sa, NULL);

	fill(argv[1]);

	/* A: second half of the buffer unmapped */
	map = mmap(NULL, 512 * 1024, PROT_READ | PROT_WRITE,
		MAP_PRIVATE | MAP_ANONYMOUS, -1, 0);
	if (map == MAP_FAILED) {
		perror("mmap");
		return 2;
	}
	memset(map, 0x55, 512 * 1024);
	munmap(map + 256 * 1024, 256 * 1024);
	for (i = 0; i < 20; i++) {
		ssize_t n;
		int err, fd;
		snprintf(path, sizeof(path), "%s/a%d", argv[1], i);
		fd = open(path, O_WRONLY | O_CREAT | O_TRUNC, 0644);
		n = write(fd, map, 512 * 1024);
		err = n < 0 ? errno : 0;
		close(fd);
		check("A", i, path, n > 0 ? n : 0, 0x55, n, err);
	}

	/* B: ftruncate() to grow, under a timer */
	for (i = 0; i < 10; i++) {
		int r, err, fd;
		snprintf(path, sizeof(path), "%s/b%d", argv[1], i);
		fd = open(path, O_WRONLY | O_CREAT | O_TRUNC, 0644);
		timer_on(1);
		r = ftruncate(fd, 256LL * 1024 * 1024);
		err = r != 0 ? errno : 0;
		timer_on(0);
		close(fd);
		check("B", i, path, r == 0 ? 256LL * 1024 * 1024 : 0, 0, r, err);
		unlink(path);
	}

	/* C: a big write, under a timer */
	big = malloc(256 * 1024 * 1024);
	if (big == NULL)
		return 2;
	memset(big, 0x55, 256 * 1024 * 1024);
	for (i = 0; i < 10; i++) {
		ssize_t n;
		int err, fd;
		snprintf(path, sizeof(path), "%s/c%d", argv[1], i);
		fd = open(path, O_WRONLY | O_CREAT | O_TRUNC, 0644);
		timer_on(1);
		n = write(fd, big, 256 * 1024 * 1024);
		err = n < 0 ? errno : 0;
		timer_on(0);
		close(fd);
		check("C", i, path, n > 0 ? n : 0, 0x55, n, err);
		unlink(path);
	}

	printf("BAD %d\n", sBad);
	return sBad != 0;
}
