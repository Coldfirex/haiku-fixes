/*
 * sqio pat <bytes>: writes a pattern to stdout
 * sqio big <folder>: reads the start, middle and end of a 4 GiB + 100 file
 * sqio low <folder> <MB to leave free>: reads while memory is low, so that
 * the file cache hands the buffer of the program to the file system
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
#define BIG ((off_t)4 << 30)

static int sFailed;
static long sTook, sLimit, sKeep;

static void
is(const char* what, int ok, long got)
{
	printf("%s %s (%ld, %s)\n", ok ? "PASS" : "FAIL", what, got,
		ok ? "-" : strerror(errno));
	fflush(stdout);
	sFailed += !ok;
}

static void
fill(unsigned char* buffer, long size)
{
	unsigned int seed = 99;
	long i;
	for (i = 0; i < size; i++) {
		seed = seed * 1103515245 + 12345;
		buffer[i] = (i >> 17) % 2 ? seed >> 16 : i >> 9;
	}
}

static long
free_mb(void)
{
	system_info info;
	get_system_info(&info);
	return (long)((info.max_pages - info.used_pages) / 256);
}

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

static long
get(int fd, unsigned char* buffer)
{
	long done = 0;
	while (done < SIZE) {
		ssize_t bytes = pread(fd, buffer + done, SIZE - done, done);
		if (bytes <= 0)
			return bytes < 0 ? -1 : done;
		done += bytes;
	}
	return done;
}

int
main(int argc, char** argv)
{
	unsigned char* out = malloc(SIZE);
	unsigned char* in = malloc(SIZE);
	char path[1024];
	long got, low = 0;
	int fd, fd2, i, r, bad = 0;
	unsigned char* mapped;
	system_info info;

	fill(out, SIZE);
	if (argc < 3)
		return 1;
	if (strcmp(argv[1], "pat") == 0)
		return fwrite(out, 1, atol(argv[2]), stdout) != (size_t)atol(argv[2]);

	if (strcmp(argv[1], "big") == 0) {
		snprintf(path, sizeof(path), "%s/big", argv[2]);
		fd = open(path, O_RDONLY);
		is("size", lseek(fd, 0, SEEK_END) == BIG + 100, fd);
		memset(in, 1, SIZE);
		got = pread(fd, in, 1024 * 1024, 0);
		is("start", got == 1024 * 1024 && memcmp(in, out, got) == 0, got);
		memset(in, 1, SIZE);
		got = pread(fd, in, 200000, BIG - 100000);
		for (i = 0; i < 100000; i++)
			bad += in[i] != 0;
		is("end", got == 100100 && bad == 0
			&& memcmp(in + 100000, out, 100) == 0, got);
		printf("SQIO-END failed %d\n", sFailed);
		return sFailed != 0;
	}

	get_system_info(&info);
	sKeep = atol(argv[3]);
	sLimit = (long)(info.max_pages / 256 * 3 / 2);
	snprintf(path, sizeof(path), "%s/data", argv[2]);
	fd = open(path, O_RDONLY);
	snprintf(path, sizeof(path), "%s/data2", argv[2]);
	fd2 = open(path, O_RDONLY);
	mapped = mmap(NULL, SIZE, PROT_READ | PROT_WRITE, MAP_PRIVATE, fd2, 0);
	memset(in, 1, SIZE);
	take();
	printf("INFO took %ld MB, free now %ld MB\n", sTook, free_mb());
	fflush(stdout);
	for (r = 0; r < 12; r++) {
		low += take();
		memset(in, 1, SIZE);
		got = get(fd, in);
		if (got != SIZE || memcmp(in, out, SIZE) != 0) {
			printf("BAD round %d: %ld\n", r, got);
			bad++;
		}
	}
	is("rounds with low memory", low >= 3, low);
	is("read", bad == 0, bad);

	snprintf(path, sizeof(path), "%s/zero", argv[2]);
	i = open(path, O_RDONLY);
	memset(in, 1, SIZE);
	take();
	got = pread(i, in, 1024 * 1024, 0);
	for (r = 0, bad = 0; r < 1024 * 1024; r++)
		bad += in[r] != 0;
	is("read a hole", got == 1024 * 1024 && bad == 0, got);

	/* the buffer is a mapped file of the same volume, not yet in memory */
	is("map", mapped != MAP_FAILED, 0);
	take();
	got = get(fd, mapped);
	is("read into a mapped file", got == SIZE && memcmp(mapped, out, SIZE) == 0,
		got);
	take();
	errno = 0;
	got = pread(fd, (void*)0x100000, 1024 * 1024, 0);
	is("read to a bad address", got <= 0 && errno == EFAULT, got);
	printf("SQIO-END failed %d\n", sFailed);
	return sFailed != 0;
}
