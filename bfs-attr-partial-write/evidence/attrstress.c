/*
 * attrstress: creates files with new attributes of many sizes and checks what
 * they hold. Usage: attrstress <dir> <seconds> <workers> <max attribute MiB>
 * Each round of a worker makes one file with: small attributes until they no
 * longer fit into the inode, one large attribute in one write, one attribute
 * that is first written at a position after its start, and a long symbolic
 * link. All are read back and compared; then the file replaces the one of the
 * round before.
 */
#include <errno.h>
#include <fcntl.h>
#include <fs_attr.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/time.h>
#include <sys/types.h>
#include <sys/wait.h>
#include <time.h>
#include <TypeConstants.h>
#include <unistd.h>

#define SMALL 24

static int gBad;
static int gWorker;

static void
bad(const char* what, const char* name, long got, long want)
{
	gBad++;
	if (gBad <= 10) {
		printf("BAD worker %d: %s %s: got %ld, want %ld, errno %s\n", gWorker,
			what, name, got, want, strerror(errno));
		fflush(stdout);
	}
}

static void
fill(unsigned char* buffer, size_t size, unsigned seed)
{
	size_t i;
	for (i = 0; i < size; i++)
		buffer[i] = (unsigned char)(seed + i * 7 + (i >> 12));
}

static void
check_attr(int fd, const char* name, off_t pos, const unsigned char* want,
	unsigned char* got, size_t size)
{
	ssize_t bytes;
	memset(got, 0xee, size);
	errno = 0;
	bytes = fs_read_attr(fd, name, B_RAW_TYPE, pos, got, size);
	if (bytes != (ssize_t)size)
		bad("read", name, (long)bytes, (long)size);
	else if (memcmp(want, got, size) != 0)
		bad("contents", name, 0, 0);
}

static int
worker(const char* dir, int seconds, size_t maxSize)
{
	unsigned char* data = malloc(maxSize + 4096);
	unsigned char* got = malloc(maxSize + 4096);
	char path[512], last[512], link[512], target[1024], name[64];
	size_t sizes[SMALL];
	time_t end = time(NULL) + seconds;
	long rounds = 0;
	double mib = 0;
	if (data == NULL || got == NULL)
		return 2;
	srand(gWorker * 7919 + 1);
	sprintf(last, "%s/w%d-last", dir, gWorker);
	sprintf(link, "%s/w%d-link", dir, gWorker);
	while (time(NULL) < end) {
		struct attr_info info;
		int i, fd;
		size_t size, length;
		off_t pos;
		ssize_t bytes;
		sprintf(path, "%s/w%d-new", dir, gWorker);
		fd = open(path, O_RDWR | O_CREAT | O_TRUNC, 0644);
		if (fd < 0) {
			bad("open", path, fd, 0);
			break;
		}
		for (i = 0; i < SMALL; i++) {
			sizes[i] = 1 + rand() % 400;
			sprintf(name, "small%d", i);
			fill(data, sizes[i], i + rounds);
			errno = 0;
			bytes = fs_write_attr(fd, name, B_RAW_TYPE, 0, data, sizes[i]);
			if (bytes != (ssize_t)sizes[i])
				bad("write", name, (long)bytes, (long)sizes[i]);
		}

		/* mostly small ones, some up to the largest size */
		size = 4096 + rand() % (rand() % 4 == 0 ? maxSize - 4096 : 262144);
		fill(data, size, rounds + 91);
		errno = 0;
		bytes = fs_write_attr(fd, "large", B_RAW_TYPE, 0, data, size);
		if (bytes != (ssize_t)size)
			bad("write", "large", (long)bytes, (long)size);
		check_attr(fd, "large", 0, data, got, size);
		mib += size / 1048576.0;

		/* the part before the position must be zeros */
		pos = 4096 + rand() % (maxSize - 8192);
		length = 4096;
		fill(data, length, rounds + 17);
		errno = 0;
		bytes = fs_write_attr(fd, "gap", B_RAW_TYPE, pos, data, length);
		if (bytes != (ssize_t)length)
			bad("write", "gap", (long)bytes, (long)length);
		check_attr(fd, "gap", pos, data, got, length);
		memset(data, 0, (size_t)pos);
		check_attr(fd, "gap", 0, data, got, (size_t)pos);
		if (fs_stat_attr(fd, "gap", &info) != 0
			|| info.size != pos + (off_t)length)
			bad("size", "gap", (long)info.size, (long)(pos + length));
		mib += pos / 1048576.0;

		for (i = 0; i < SMALL; i++) {
			sprintf(name, "small%d", i);
			fill(data, sizes[i], i + rounds);
			check_attr(fd, name, 0, data, got, sizes[i]);
		}
		close(fd);

		length = 200 + rand() % 800;
		for (i = 0; i < (int)length; i++)
			target[i] = 'a' + (i + rounds) % 26;
		target[length] = 0;
		unlink(link);
		errno = 0;
		if (symlink(target, link) != 0)
			bad("symlink", link, -1, 0);
		else {
			bytes = readlink(link, (char*)got, 1024);
			if (bytes != (ssize_t)length || memcmp(got, target, length) != 0)
				bad("readlink", link, (long)bytes, (long)length);
		}

		errno = 0;
		if (rename(path, last) != 0)
			bad("rename", path, -1, 0);
		rounds++;
	}
	printf("worker %d: %ld files, %.0f MiB of attributes, bad %d\n", gWorker,
		rounds, mib, gBad);
	fflush(stdout);
	return gBad != 0 || rounds == 0;
}

int
main(int argc, char** argv)
{
	int workers, i, status, failed = 0;
	if (argc != 5)
		return 2;
	workers = atoi(argv[3]);
	fflush(stdout);
	for (i = 0; i < workers; i++) {
		if (fork() == 0) {
			gWorker = i;
			_exit(worker(argv[1], atoi(argv[2]),
				(size_t)atoi(argv[4]) << 20));
		}
	}
	while (wait(&status) > 0) {
		if (status != 0) {
			failed++;
			if (WIFSIGNALED(status))
				printf("a worker was killed by signal %d\n", WTERMSIG(status));
		}
	}
	printf("ATTRSTRESS workers %d failed %d\n", workers, failed);
	return failed != 0;
}
