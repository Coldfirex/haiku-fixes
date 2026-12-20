/*
 * fatgap.c <dir> [rounds]: does an interrupted or failed zero fill leave old disk data in a grown file?
 * 1. fill the volume's free space with 0xAA in <dir>/fill (up to 1 GiB), fsync, unlink, sync: freed clusters keep 0xAA.
 * 2. a 20 ms SIGALRM timer with an empty handler (no SA_RESTART), like stress-ng's run timer.
 * 3. each round: ftruncate a new file to 512 MiB, then (A) report the result, the size, and the first non-zero byte;
 *    ftruncate back to 0; then (B) pwrite 1 byte at 512 MiB (a gap) and scan the gap the same way; ftruncate to 0.
 * POSIX (ftruncate, write): the extended part and a gap read as zeros.
 */
#include <errno.h>
#include <fcntl.h>
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <sys/time.h>
#include <unistd.h>

#define CHUNK (1024 * 1024)
#define GROW (512LL * 1024 * 1024)

static void
on_alarm(int sig)
{
	(void)sig;
}

static long long
first_nonzero(int fd, long long size, unsigned char* buf, long long* count)
{
	long long first = -1, pos;
	*count = 0;
	for (pos = 0; pos < size; pos += CHUNK) {
		ssize_t n, i;
		size_t want = size - pos < CHUNK ? (size_t)(size - pos) : CHUNK;
		do
			n = pread(fd, buf, want, pos);
		while (n < 0 && errno == EINTR);
		if (n <= 0)
			break;
		for (i = 0; i < n; i++) {
			if (buf[i] != 0) {
				if (first < 0)
					first = pos + i;
				(*count)++;
			}
		}
	}
	return first;
}

int
main(int argc, char** argv)
{
	char path[1024];
	unsigned char* buf = malloc(CHUNK);
	int rounds = argc > 2 ? atoi(argv[2]) : 10, r, fd;
	long long filled = 0;
	struct sigaction sa;
	struct itimerval it;

	if (argc < 2 || buf == NULL) {
		fprintf(stderr, "usage: %s <dir on the FAT volume> [rounds]\n", argv[0]);
		return 2;
	}
	snprintf(path, sizeof(path), "%s/fill", argv[1]);
	fd = open(path, O_CREAT | O_TRUNC | O_WRONLY, 0644);
	if (fd < 0) {
		perror("open fill");
		return 1;
	}
	memset(buf, 0xaa, CHUNK);
	while (filled < 1024LL * 1024 * 1024 && write(fd, buf, CHUNK) == CHUNK)
		filled += CHUNK;
	fsync(fd);
	close(fd);
	unlink(path);
	sync();
	printf("filled and freed %lld MiB of 0xAA\n", filled / CHUNK);

	memset(&sa, 0, sizeof(sa));
	sa.sa_handler = on_alarm;
	sigaction(SIGALRM, &sa, NULL);
	it.it_interval.tv_sec = 0;
	it.it_interval.tv_usec = 20000;
	it.it_value = it.it_interval;
	setitimer(ITIMER_REAL, &it, NULL);

	snprintf(path, sizeof(path), "%s/grow", argv[1]);
	fd = open(path, O_CREAT | O_TRUNC | O_RDWR, 0644);
	if (fd < 0) {
		perror("open grow");
		return 1;
	}
	for (r = 1; r <= rounds; r++) {
		struct stat st;
		long long first, count;
		int ret = ftruncate(fd, GROW), err = errno;
		fstat(fd, &st);
		first = first_nonzero(fd, st.st_size, buf, &count);
		printf("round %d A ftruncate: %s, size %lld, non-zero bytes %lld (first at %lld)\n", r,
			ret == 0 ? "ok" : strerror(err), (long long)st.st_size, count, first);
		while (ftruncate(fd, 0) < 0 && errno == EINTR)
			;
		{
			ssize_t n = pwrite(fd, "x", 1, GROW);
			err = errno;
			fstat(fd, &st);
			first = first_nonzero(fd, st.st_size - 1 > 0 ? st.st_size - 1 : 0, buf, &count);
			printf("round %d B pwrite past end: %s, size %lld, non-zero bytes in the gap %lld (first at %lld)\n",
				r, n == 1 ? "ok" : strerror(err), (long long)st.st_size, count, first);
		}
		while (ftruncate(fd, 0) < 0 && errno == EINTR)
			;
		fflush(stdout);
	}
	close(fd);
	unlink(path);
	printf("FATGAP-END\n");
	return 0;
}
