/*
 * comp flag <image>: marks the root folder of an NTFS image as compressed
 * comp write <folder> <MB to leave free, 0 = don't take memory>
 * comp check <folder>: sizes and contents, after mounting again
 */
#include <errno.h>
#include <fcntl.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/mman.h>
#include <sys/stat.h>
#include <unistd.h>
#include <OS.h>

#define K 1024
#define MAXSIZE (3 * 1024 * K)

/* first: bytes written first; pos, count: the write that makes it grow;
   end: size set with ftruncate() before, 0 = none; mix: data that doesn't
   get smaller */
static const struct { long first, pos, count, end; int mix; } kCases[] = {
	{ 90 * K, 36 * K, 92 * K, 0, 0 },
	{ 90 * K, 36 * K, 92 * K, 0, 1 },
	{ 90 * K, 90 * K, 1000 * K + 123, 0, 0 },
	{ 90 * K, 90 * K, 1000 * K + 123, 0, 1 },
	{ 0, 0, 2048 * K + 77, 0, 0 },
	{ 0, 0, 2048 * K + 77, 0, 1 },
	{ 90 * K, 200 * K + 5, 300 * K, 0, 0 },
	{ 90 * K, 100 * K, 200 * K, 1024 * K, 0 },
};
#define CASES (int)(sizeof(kCases) / sizeof(kCases[0]))

static unsigned char* sData;
static long sTook;

static long
size_of(int c)
{
	long size = kCases[c].pos + kCases[c].count;
	return kCases[c].end > size ? kCases[c].end : size;
}

static void
expect(int c)
{
	unsigned int seed = 12345 + c;
	long i, end = kCases[c].pos + kCases[c].count;
	memset(sData, 0, MAXSIZE);
	for (i = 0; i < end; i++) {
		seed = seed * 1103515245 + 12345;
		if (i >= kCases[c].first && i < kCases[c].pos)
			continue;
		sData[i] = kCases[c].mix ? seed >> 16 : (i >> 10) + c + 1;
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
take(long keep, long limit)
{
	while (free_mb() > keep && sTook < limit) {
		char* chunk = malloc(1024 * K);
		if (chunk == NULL)
			break;
		memset(chunk, sTook + 1, 1024 * K);
		if (sTook % 8 != 0)
			mlock(chunk, 1024 * K);
		sTook++;
	}
	return free_mb() <= keep + 8;
}

static int
flag_root(const char* image)
{
	unsigned char b[1024];
	unsigned int cluster, a, v;
	off_t at;
	int fd = open(image, O_RDWR);
	if (fd < 0 || pread(fd, b, 512, 0) != 512 || memcmp(b + 3, "NTFS", 4) != 0)
		return 1;
	cluster = (b[11] | b[12] << 8) * b[13];
	at = (off_t)(b[48] | b[49] << 8 | b[50] << 16) * cluster + 5 * 1024;
	if (pread(fd, b, 1024, at) != 1024 || memcmp(b, "FILE", 4) != 0)
		return 2;
	a = b[20] | b[21] << 8;
	if (b[a] != 0x10)
		return 3;
	v = a + (b[a + 20] | b[a + 21] << 8) + 32;
	b[v + 1] |= 0x08;
	return pwrite(fd, b, 1024, at) == 1024 && fsync(fd) == 0 ? 0 : 4;
}

int
main(int argc, char** argv)
{
	char path[1024];
	system_info info;
	int c, bad = 0;
	long keep;

	if (argc < 3)
		return 1;
	if (strcmp(argv[1], "flag") == 0) {
		c = flag_root(argv[2]);
		printf("INFO flag %d\n", c);
		return c;
	}
	sData = malloc(MAXSIZE);
	memset(sData, 0, MAXSIZE);
	get_system_info(&info);

	for (c = 0; c < CASES; c++) {
		int fd;
		snprintf(path, sizeof(path), "%s/c%d", argv[2], c);
		expect(c);
		if (strcmp(argv[1], "write") == 0) {
			long got = 0, done = 0;
			int low = 0, error = 0;
			keep = atol(argv[3]);
			fd = open(path, O_RDWR | O_CREAT | O_TRUNC, 0644);
			if (kCases[c].first > 0
				&& pwrite(fd, sData, kCases[c].first, 0) != kCases[c].first)
				error = errno;
			fsync(fd);
			if (kCases[c].end > 0 && ftruncate(fd, kCases[c].end) != 0)
				error = errno;
			if (keep > 0)
				low = take(keep, (long)(info.max_pages / 256 * 3 / 2));
			while (error == 0 && done < kCases[c].count) {
				got = pwrite(fd, sData + kCases[c].pos + done,
					kCases[c].count - done, kCases[c].pos + done);
				if (got <= 0) {
					error = got < 0 ? errno : -1;
					break;
				}
				done += got;
			}
			if (fsync(fd) != 0 && error == 0)
				error = errno;
			printf("INFO case %d low %d wrote %ld of %ld, error %s\n", c, low,
				done, kCases[c].count, error ? strerror(error) : "-");
			close(fd);
		} else {
			struct stat st;
			unsigned char* in = calloc(1, MAXSIZE);
			long i, got, wrong = 0, first = -1;
			fd = open(path, O_RDONLY);
			if (fd < 0 || fstat(fd, &st) != 0) {
				printf("FAIL case %d missing\n", c);
				bad++;
				continue;
			}
			got = pread(fd, in, MAXSIZE, 0);
			for (i = 0; i < size_of(c); i++) {
				if (i >= got || in[i] != sData[i]) {
					if (first < 0)
						first = i;
					wrong++;
				}
			}
			printf("%s case %d size %ld (expected %ld) read %ld wrong %ld "
				"from %ld, blocks %ld\n",
				st.st_size == size_of(c) && wrong == 0 ? "PASS" : "FAIL", c,
				(long)st.st_size, size_of(c), got, wrong, first,
				(long)st.st_blocks);
			if (st.st_size != size_of(c) || wrong != 0)
				bad++;
			free(in);
			close(fd);
		}
	}
	printf("COMP %s bad %d\n", argv[1], bad);
	return bad != 0;
}
