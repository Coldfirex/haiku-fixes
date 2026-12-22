/* fatwr.c <dir>: does write() report what it wrote, and does a short or
 * failed append leave old disk data in the file?
 * Fills 1 GiB of 0xAA, deletes it, then:
 *  B: 3 x append 2 MiB from a buffer whose second MiB is unmapped (no
 *     signals): expect 1 MiB written, file grows 1 MiB, all 0x55.
 *  A: 40 x append 16 MiB of 0x55 under a 20 ms SIGALRM timer (empty
 *     handler, no SA_RESTART): sum of returned sizes must equal the file
 *     size, and every byte must be 0x55.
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

#define MB (1024 * 1024)

static void on_alarm(int s) { (void)s; }

static long long
scan(int fd, off_t size, off_t* firstBad)
{
	static unsigned char buf[MB];
	long long bad = 0;
	off_t pos = 0;
	*firstBad = -1;
	while (pos < size) {
		ssize_t n = pread(fd, buf, sizeof(buf), pos);
		if (n <= 0)
			break;
		for (ssize_t i = 0; i < n; i++) {
			if (buf[i] != 0x55) {
				if (*firstBad < 0)
					*firstBad = pos + i;
				bad++;
			}
		}
		pos += n;
	}
	return bad;
}

int
main(int argc, char** argv)
{
	char path[1024];
	if (argc < 2)
		return 2;
	snprintf(path, sizeof(path), "%s/fill", argv[1]);
	int fd = open(path, O_CREAT | O_TRUNC | O_WRONLY, 0644);
	unsigned char* aa = malloc(MB);
	memset(aa, 0xAA, MB);
	for (int i = 0; i < 1024; i++)
		if (write(fd, aa, MB) != MB) {
			printf("fill stopped at %d MiB\n", i);
			break;
		}
	fsync(fd);
	close(fd);
	unlink(path);
	sync();
	printf("filled and freed 1024 MiB of 0xAA\n");

	snprintf(path, sizeof(path), "%s/wr", argv[1]);
	struct stat st;
	off_t firstBad;

	/* B: half-unmapped buffer */
	for (int round = 1; round <= 3; round++) {
		unlink(path);
		fd = open(path, O_CREAT | O_TRUNC | O_RDWR | O_APPEND, 0644);
		unsigned char* b = mmap(NULL, 2 * MB, PROT_READ | PROT_WRITE,
			MAP_PRIVATE | MAP_ANON, -1, 0);
		memset(b, 0x55, 2 * MB);
		munmap(b + MB, MB);
		ssize_t r = write(fd, b, 2 * MB);
		int e = errno;
		fstat(fd, &st);
		long long bad = scan(fd, st.st_size, &firstBad);
		printf("B round %d: write returned %zd%s%s, size %lld, non-0x55 bytes "
			"%lld (first at %lld) %s\n", round, r, r < 0 ? " " : "",
			r < 0 ? strerror(e) : "", (long long)st.st_size, bad,
			(long long)firstBad,
			bad == 0 && st.st_size == (r < 0 ? 0 : r) ? "OK" : "WRONG");
		munmap(b, MB);
		close(fd);
	}

	/* A: appends under a timer, 5 rounds */
	for (int round = 1; round <= 5; round++) {
	unlink(path);
	fd = open(path, O_CREAT | O_TRUNC | O_RDWR | O_APPEND, 0644);
	unsigned char* d = malloc(16 * MB);
	memset(d, 0x55, 16 * MB);
	struct sigaction sa;
	memset(&sa, 0, sizeof(sa));
	sa.sa_handler = on_alarm;
	sigaction(SIGALRM, &sa, NULL);
	struct itimerval it = { { 0, 20000 }, { 0, 20000 } };
	setitimer(ITIMER_REAL, &it, NULL);
	long long sum = 0;
	int eintr = 0, shortw = 0, other = 0;
	for (int i = 0; i < 40; i++) {
		ssize_t r = write(fd, d, 16 * MB);
		if (r < 0) {
			if (errno == EINTR)
				eintr++;
			else
				other++;
		} else {
			if (r < 16 * MB)
				shortw++;
			sum += r;
		}
	}
	struct itimerval off = { { 0, 0 }, { 0, 0 } };
	setitimer(ITIMER_REAL, &off, NULL);
	fstat(fd, &st);
	long long bad = scan(fd, st.st_size, &firstBad);
	printf("A round %d: 40 appends of 16 MiB: reported %lld, size %lld, EINTR %d, "
		"short %d, other errors %d, non-0x55 bytes %lld (first at %lld) %s\n",
		round, sum, (long long)st.st_size, eintr, shortw, other, bad,
		(long long)firstBad,
		bad == 0 && sum == st.st_size ? "OK" : "WRONG");
	close(fd);
	unlink(path);
	free(d);
	}
	printf("FATWR-END\n");
	return 0;
}
