/*
 * shrinkstress.c: grow and shrink fragmented files around run boundaries.
 *
 *   shrinkstress run <dir> <files> <seed> <ops>
 *     Each op picks a file: appends 1-8 KiB (open, write, close, so the
 *     files interleave on disk and their preallocation is trimmed), or
 *     cuts up to 16 KiB off its end (half of the time to a multiple of
 *     4 KiB), or fsyncs it.
 *   shrinkstress verify <dir> <files>
 *     Checks every byte of every file against the content written.
 *
 * A byte's value only depends on its file and offset, so a file's content is
 * known from its size alone, whatever happened to it before.
 */
#include <errno.h>
#include <fcntl.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <unistd.h>

static long sMaxSize = 24 * 1024 * 1024;
	/* SS_MAX in the environment overrides it */


static unsigned char
expected(int file, off_t offset)
{
	return (unsigned char)((offset / 512) * 31 + offset % 512 + file * 77);
}


static unsigned long sSeed;

static unsigned long
next_random(void)
{
	sSeed = sSeed * 1103515245UL + 12345UL;
	return (sSeed >> 8) & 0xffffff;
}


/* the last operations on each file, for a report */
#define HISTORY	12
#define MAX_FILES	32
static char sHistory[MAX_FILES][HISTORY][80];
static int sHistoryNext[MAX_FILES];


static FILE* sLog;

static void
note(int file, long op, const char* what, off_t from, off_t to)
{
	if (sLog != NULL) {
		fprintf(sLog, "f%d op %ld %s %lld -> %lld\n", file, op, what,
			(long long)from, (long long)to);
	}
	if (file >= MAX_FILES)
		return;
	snprintf(sHistory[file][sHistoryNext[file]++ % HISTORY], 80,
		"op %ld %s %lld -> %lld", op, what, (long long)from, (long long)to);
}


static void
print_history(int file)
{
	int k;
	for (k = 0; k < HISTORY; k++) {
		printf("  f%d %s\n", file, sHistory[file][(sHistoryNext[file] + k)
			% HISTORY]);
	}
}


/* reads the last 32 KiB back (from the cache, as a rule) */
static int
check_tail(const char* path, int file, long op, const char* when)
{
	static unsigned char buffer[32768];
	struct stat st;
	off_t start;
	ssize_t bytes, i;
	int fd = open(path, O_RDONLY);

	if (fd < 0 || fstat(fd, &st) != 0)
		return 0;
	start = st.st_size > (off_t)sizeof(buffer)
		? st.st_size - (off_t)sizeof(buffer) : 0;
	bytes = pread(fd, buffer, sizeof(buffer), start);
	close(fd);
	for (i = 0; i < bytes; i++) {
		if (buffer[i] == expected(file, start + i))
			continue;
		printf("CACHED f%d op %ld %s: bad byte at %lld, size %lld\n", file, op,
			when, (long long)(start + i), (long long)st.st_size);
		print_history(file);
		return 1;
	}
	return 0;
}


/* SS_GUARD: report how much of each file has been synced and not cut since */
static off_t sSynced[MAX_FILES];

static void
report_synced(int file, off_t size)
{
	if (getenv("SS_GUARD") == NULL || file >= MAX_FILES)
		return;
	sSynced[file] = size;
	printf("G %d %lld\n", file, (long long)size);
	fflush(stdout);
}


static void
make_path(char* path, size_t size, const char* dir, int file)
{
	snprintf(path, size, "%s/f%d", dir, file);
}


static int
do_run(const char* dir, int files, unsigned long seed, long ops)
{
	char path[1024];
	unsigned char buffer[8192];
	long op;
	long appends = 0, truncates = 0, syncs = 0;
	int check;

	sSeed = seed;
	check = getenv("SS_CHECK") != NULL;
	if (getenv("SS_LOG") != NULL)
		sLog = fopen(getenv("SS_LOG"), "a");
	for (op = 0; op < ops; op++) {
		int file = (int)(next_random() % files);
		unsigned long what = next_random() % 100;
		struct stat st;
		int fd;

		make_path(path, sizeof(path), dir, file);
		if (stat(path, &st) != 0)
			st.st_size = 0;

		if (what < 70 || st.st_size == 0) {
			size_t length = 1024 * (1 + next_random() % 8);
			size_t i;
			if (st.st_size + (off_t)length > sMaxSize)
				continue;
			for (i = 0; i < length; i++)
				buffer[i] = expected(file, st.st_size + i);
			fd = open(path, O_WRONLY | O_CREAT | O_APPEND, 0644);
			if (fd < 0 || write(fd, buffer, length) != (ssize_t)length) {
				fprintf(stderr, "append %s: %s\n", path, strerror(errno));
				return 1;
			}
			close(fd);
			note(file, op, "append", st.st_size, st.st_size + length);
			if (check && check_tail(path, file, op, "after append"))
				return 1;
			appends++;
		} else if (what < 90) {
			off_t cut = (off_t)(next_random() % 16384);
			off_t size = st.st_size > cut ? st.st_size - cut : 0;
			if (next_random() % 2 == 0)
				size &= ~(off_t)4095;
			if (file < MAX_FILES && size < sSynced[file])
				report_synced(file, size);
			if (truncate(path, size) != 0) {
				fprintf(stderr, "truncate %s: %s\n", path, strerror(errno));
				return 1;
			}
			note(file, op, "cut", st.st_size, size);
			if (check && check_tail(path, file, op, "after cut"))
				return 1;
			truncates++;
		} else {
			fd = open(path, O_RDWR);
			if (fd < 0 || fsync(fd) != 0) {
				fprintf(stderr, "fsync %s: %s\n", path, strerror(errno));
				return 1;
			}
			close(fd);
			if (getenv("SS_GUARD") != NULL)
				sync();
			report_synced(file, st.st_size);
			note(file, op, "fsync", st.st_size, st.st_size);
			syncs++;
		}
	}
	if (sLog != NULL)
		fclose(sLog);
	printf("run: %ld appends, %ld truncates, %ld fsyncs\n", appends, truncates,
		syncs);
	return 0;
}


static int
do_verify(const char* dir, int files)
{
	char path[1024];
	unsigned char buffer[65536];
	int file;
	long long total = 0, bad = 0;

	for (file = 0; file < files; file++) {
		off_t offset = 0;
		long long fileBad = 0;
		ssize_t bytes;
		int fd;

		make_path(path, sizeof(path), dir, file);
		fd = open(path, O_RDONLY);
		if (fd < 0)
			continue;
		while ((bytes = read(fd, buffer, sizeof(buffer))) > 0) {
			ssize_t i;
			for (i = 0; i < bytes; i++) {
				if (buffer[i] != expected(file, offset + i)) {
					if (fileBad == 0) {
						printf("f%d: first bad byte at %lld\n", file,
							(long long)(offset + i));
					}
					fileBad++;
				}
			}
			offset += bytes;
		}
		if (bytes < 0)
			printf("f%d: read error at %lld: %s\n", file, (long long)offset,
				strerror(errno));
		close(fd);
		total += offset;
		bad += fileBad;
	}
	printf("verify: %lld bytes, %lld bad\n", total, bad);
	return bad != 0 ? 1 : 0;
}


int
main(int argc, char** argv)
{
	if (getenv("SS_MAX") != NULL)
		sMaxSize = atol(getenv("SS_MAX"));

	if (argc == 6 && strcmp(argv[1], "run") == 0)
		return do_run(argv[2], atoi(argv[3]), strtoul(argv[4], NULL, 10),
			atol(argv[5]));
	if (argc == 4 && strcmp(argv[1], "verify") == 0)
		return do_verify(argv[2], atoi(argv[3]));

	fprintf(stderr, "usage: %s run <dir> <files> <seed> <ops>\n"
		"       %s verify <dir> <files>\n", argv[0], argv[0]);
	return 2;
}
