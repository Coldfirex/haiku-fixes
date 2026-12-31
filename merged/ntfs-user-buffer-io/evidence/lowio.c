/*
 * lowio <folder> <MB to leave free>: reads and writes a file while memory is
 * low, so that the file cache hands the buffer of the program to the file
 * system. Prints a PASS or FAIL line for each check.
 */
#include <errno.h>
#include <fcntl.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/mman.h>
#include <sys/types.h>
#include <unistd.h>

#include <OS.h>

#define SIZE (8 * 1024 * 1024 + 1234)
#define ROUNDS 12

static int sFailed;


static void
is(const char* what, int ok, long got, int error)
{
	printf("%s %s (%ld, %s)\n", ok ? "PASS" : "FAIL", what, got,
		ok ? "-" : strerror(error));
	fflush(stdout);
	if (!ok)
		sFailed++;
}


static long
free_mb(void)
{
	system_info info;
	get_system_info(&info);
	return (long)((info.max_pages - info.used_pages) / 256);
}


static void
fill(unsigned char* buffer, int seed)
{
	int i;
	for (i = 0; i < SIZE; i++)
		buffer[i] = (unsigned char)(i * 7 + (i >> 12) + seed);
}


static long
transfer(int fd, unsigned char* buffer, int doWrite)
{
	long done = 0;
	while (done < SIZE) {
		ssize_t bytes = doWrite
			? pwrite(fd, buffer + done, SIZE - done, done)
			: pread(fd, buffer + done, SIZE - done, done);
		if (bytes <= 0)
			return bytes < 0 ? -1 : done;
		done += bytes;
	}
	return done;
}


static long sTook, sLimit, sKeep;


/* takes memory, 1 MB at a time, and keeps it from being written to swap */
static int
take(void)
{
	while (free_mb() > sKeep && sTook < sLimit) {
		char* chunk = malloc(1024 * 1024);
		if (chunk == NULL)
			break;
		memset(chunk, sTook + 1, 1024 * 1024);
		if (sTook % 8 != 0)
			mlock(chunk, 1024 * 1024);
		sTook++;
	}
	return free_mb() <= sKeep + 8;
}


int
main(int argc, char** argv)
{
	char path[1024], other[1024];
	unsigned char* out = malloc(SIZE);
	unsigned char* in = malloc(SIZE);
	unsigned char* mapped;
	long low = 0, got;
	system_info info;
	int fd, fd2, i, r, bad = 0, error;
	bigtime_t start, writing = 0, reading = 0;

	/* not more than what memory and swap hold: the kernel kills programs then */
	get_system_info(&info);
	sKeep = atol(argv[2]);
	sLimit = (long)(info.max_pages / 256 * 3 / 2);

	snprintf(path, sizeof(path), "%s/lowio.1", argv[1]);
	snprintf(other, sizeof(other), "%s/lowio.2", argv[1]);
	fd = open(path, O_RDWR | O_CREAT | O_TRUNC, 0644);
	fd2 = open(other, O_RDWR | O_CREAT | O_TRUNC, 0644);
	if (fd < 0 || fd2 < 0 || out == NULL || in == NULL) {
		printf("FAIL setup %s\n", strerror(errno));
		return 1;
	}
	fill(out, 1);
	got = transfer(fd2, out, 1);
	is("write with enough memory", got == SIZE, got, errno);
	fsync(fd2);
	mapped = mmap(NULL, SIZE, PROT_READ, MAP_SHARED, fd2, 0);
	memset(in, 1, SIZE);

	take();
	printf("INFO took %ld MB, free now %ld MB\n", sTook, free_mb());
	fflush(stdout);

	for (r = 0; r < ROUNDS; r++) {
		int isLow = take();
		low += isLow;
		fill(out, r + 2);
		start = system_time();
		got = transfer(fd, out, 1);
		if (isLow)
			writing += system_time() - start;
		if (got != SIZE) {
			printf("BAD write round %d: %ld %s\n", r, got, strerror(errno));
			bad++;
			continue;
		}
		memset(in, 0, SIZE);
		start = system_time();
		got = transfer(fd, in, 0);
		if (isLow)
			reading += system_time() - start;
		if (got != SIZE || memcmp(in, out, SIZE) != 0) {
			printf("BAD read round %d: %ld %s\n", r, got, strerror(errno));
			bad++;
		}
	}
	printf("INFO %ld low rounds, each writing %d ms, reading %d ms\n",
		low, (int)(writing / 1000 / (low + !low)),
		(int)(reading / 1000 / (low + !low)));
	printf("INFO took %ld MB in all\n", sTook);
	is("rounds with low memory", low >= 3, low, 0);
	is("write and read back", bad == 0, bad, 0);

	/* the buffer is a mapped file of the same volume, not yet in memory */
	if (mapped != MAP_FAILED) {
		printf("INFO low for the mapped file: %d\n", take());
		got = transfer(fd, mapped, 1);
		error = errno;
		is("write from a mapped file", got == SIZE, got, error);
		memset(in, 0, SIZE);
		got = transfer(fd, in, 0);
		fill(out, 1);
		is("its data", got == SIZE && memcmp(in, out, SIZE) == 0, got, errno);
	}

	/* buffers that are not there have to give an error */
	printf("INFO low for the bad address: %d\n", take());
	fflush(stdout);
	errno = 0;
	got = pwrite(fd, (void*)0x100000, 1024 * 1024, 0);
	is("write from a bad address", got <= 0 && errno == EFAULT, got, errno);
	take();
	errno = 0;
	got = pread(fd, (void*)0x100000, 1024 * 1024, 0);
	is("read to a bad address", got <= 0 && errno == EFAULT, got, errno);

	/* reads around the end of the file */
	got = pread(fd, in, 100000, SIZE - 1000);
	is("read across the end", got == 1000, got, errno);
	got = pread(fd, in, 1000, SIZE);
	is("read at the end", got == 0, got, errno);

	for (i = 0; i < 1; i++)
		close(fd);
	unlink(path);
	unlink(other);
	printf("LOWIO-END failed %d\n", sFailed);
	return sFailed != 0;
}
