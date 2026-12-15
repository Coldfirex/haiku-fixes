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

#define MAX_SIZE	(24 * 1024 * 1024)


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

	sSeed = seed;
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
			if (st.st_size + (off_t)length > MAX_SIZE)
				continue;
			for (i = 0; i < length; i++)
				buffer[i] = expected(file, st.st_size + i);
			fd = open(path, O_WRONLY | O_CREAT | O_APPEND, 0644);
			if (fd < 0 || write(fd, buffer, length) != (ssize_t)length) {
				fprintf(stderr, "append %s: %s\n", path, strerror(errno));
				return 1;
			}
			close(fd);
			appends++;
		} else if (what < 90) {
			off_t cut = (off_t)(next_random() % 16384);
			off_t size = st.st_size > cut ? st.st_size - cut : 0;
			if (next_random() % 2 == 0)
				size &= ~(off_t)4095;
			if (truncate(path, size) != 0) {
				fprintf(stderr, "truncate %s: %s\n", path, strerror(errno));
				return 1;
			}
			truncates++;
		} else {
			fd = open(path, O_RDWR);
			if (fd < 0 || fsync(fd) != 0) {
				fprintf(stderr, "fsync %s: %s\n", path, strerror(errno));
				return 1;
			}
			close(fd);
			syncs++;
		}
	}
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
	if (argc == 6 && strcmp(argv[1], "run") == 0)
		return do_run(argv[2], atoi(argv[3]), strtoul(argv[4], NULL, 10),
			atol(argv[5]));
	if (argc == 4 && strcmp(argv[1], "verify") == 0)
		return do_verify(argv[2], atoi(argv[3]));

	fprintf(stderr, "usage: %s run <dir> <files> <seed> <ops>\n"
		"       %s verify <dir> <files>\n", argv[0], argv[0]);
	return 2;
}
