/*
 * nrs run <folder> <seconds> | nrs check <folder>
 *
 * Several threads replace, rename, remove, read, and list the same files.
 * Every file is written once under a temporary name, and its contents tell
 * what they have to be, so a reader notices any wrong byte. "check" reads
 * all files and looks for leftovers.
 */
#include <dirent.h>
#include <errno.h>
#include <fcntl.h>
#include <pthread.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <unistd.h>

#include <OS.h>

#define DIRS 4
#define NAMES 8
#define MAX_SIZE (3 * 1024 * 1024)
#define MAGIC 0x4e525331

typedef struct { unsigned magic, owner, seq, size; } header;
enum { WRITE, RENAME, MOVE, UNLINK, READ, LIST, OPS };
static const char* kNames[OPS] = { "write", "replace", "move", "remove",
	"read", "list" };

static const char* sRoot;
static volatile int sStop;
static pthread_mutex_t sLock = PTHREAD_MUTEX_INITIALIZER;
static long sDone[OPS], sMissing[OPS], sNoMemory[OPS], sBad[OPS];
static bigtime_t sLongest[OPS];
static int sPrinted;


static void
note(int op, bigtime_t start, int error, const char* what, const char* path)
{
	bigtime_t time = system_time() - start;
	pthread_mutex_lock(&sLock);
	if (time > sLongest[op])
		sLongest[op] = time;
	if (error == 0 && what == NULL)
		sDone[op]++;
	else if (what == NULL && error == ENOENT && op != WRITE && op != RENAME)
		sMissing[op]++;
	else if (what == NULL && error == ENOMEM)
		sNoMemory[op]++;
	else {
		sBad[op]++;
		if (sPrinted++ < 20) {
			printf("BAD %s %s: %s (%s) after %d ms, at %d s\n", kNames[op], path,
				what != NULL ? what : "failed", strerror(error),
				(int)(time / 1000), (int)(real_time_clock()));
		}
	}
	pthread_mutex_unlock(&sLock);
}


static void
fill(unsigned char* buffer, const header* h)
{
	unsigned i;
	memcpy(buffer, h, sizeof(*h));
	for (i = sizeof(*h); i < h->size; i++)
		buffer[i] = h->owner * 31 + h->seq * 17 + i * 7 + (i >> 8);
}


/* Returns NULL if the open file is right, or what is wrong. */
static const char*
verify(int fd, unsigned char* buffer, int* _error)
{
	header h;
	unsigned i;
	size_t got = 0;
	*_error = 0;
	while (got < MAX_SIZE + 1) {
		ssize_t n = pread(fd, buffer + got, MAX_SIZE + 1 - got, got);
		if (n < 0) {
			*_error = errno;
			return errno == ENOMEM ? NULL : "read failed";
		}
		if (n == 0)
			break;
		got += n;
	}
	if (got < sizeof(h))
		return "too short";
	memcpy(&h, buffer, sizeof(h));
	if (h.magic != MAGIC)
		return "wrong start";
	if (h.size != got)
		return "wrong size";
	for (i = sizeof(h); i < h.size; i++) {
		if (buffer[i] != (unsigned char)(h.owner * 31 + h.seq * 17 + i * 7
				+ (i >> 8)))
			return "wrong contents";
	}
	return NULL;
}


static void
target(char* path, unsigned* seed)
{
	sprintf(path, "%s/d%d/f%d", sRoot, rand_r(seed) % DIRS,
		rand_r(seed) % NAMES);
}


static void*
saver(void* data)
{
	unsigned id = (unsigned)(addr_t)data, seed = id * 7919 + 1, seq = 0;
	unsigned char* buffer = malloc(MAX_SIZE);
	char temp[512], path[512];
	while (!sStop) {
		header h = { MAGIC, id, ++seq, 0 };
		int kind = rand_r(&seed) % 20, fd, error = 0;
		size_t done = 0;
		bigtime_t start = system_time();
		h.size = sizeof(h) + rand_r(&seed)
			% (kind == 0 ? MAX_SIZE - 100 : kind < 6 ? 300000 : 8000);
		fill(buffer, &h);
		sprintf(temp, "%s/d%d/t%u-%u", sRoot, rand_r(&seed) % DIRS, id, seq);
		fd = open(temp, O_WRONLY | O_CREAT | O_EXCL, 0644);
		if (fd < 0) {
			note(WRITE, start, errno, NULL, temp);
			continue;
		}
		while (done < h.size) {
			ssize_t n = write(fd, buffer + done, h.size - done);
			if (n <= 0) {
				error = n < 0 ? errno : EIO;
				break;
			}
			done += n;
		}
		if (close(fd) != 0 && error == 0)
			error = errno;
		note(WRITE, start, error, NULL, temp);
		if (error == 0) {
			target(path, &seed);
			start = system_time();
			error = rename(temp, path) != 0 ? errno : 0;
			note(RENAME, start, error, NULL, path);
		}
		if (error != 0)
			unlink(temp);
	}
	free(buffer);
	return NULL;
}


static void*
remover(void* data)
{
	unsigned seed = (unsigned)(addr_t)data * 104729 + 3;
	char path[512], other[512];
	while (!sStop) {
		bigtime_t start;
		int result;
		target(path, &seed);
		if (rand_r(&seed) % 2 == 0) {
			target(other, &seed);
			start = system_time();
			result = rename(path, other);
			note(MOVE, start, result != 0 ? errno : 0, NULL, path);
		} else {
			start = system_time();
			result = unlink(path);
			note(UNLINK, start, result != 0 ? errno : 0, NULL, path);
		}
		snooze(rand_r(&seed) % 20000);
	}
	return NULL;
}


static void*
reader(void* data)
{
	unsigned seed = (unsigned)(addr_t)data * 15485863 + 5;
	unsigned char* buffer = malloc(MAX_SIZE + 1);
	char path[512];
	while (!sStop) {
		bigtime_t start = system_time();
		const char* what;
		int fd, error;
		target(path, &seed);
		fd = open(path, O_RDONLY);
		if (fd < 0) {
			note(READ, start, errno, NULL, path);
			continue;
		}
		what = verify(fd, buffer, &error);
		note(READ, start, error, what, path);
		if (rand_r(&seed) % 3 == 0) {
			/* it may be replaced or removed meanwhile */
			snooze(rand_r(&seed) % 50000);
			start = system_time();
			what = verify(fd, buffer, &error);
			note(READ, start, error, what, path);
		}
		close(fd);
	}
	free(buffer);
	return NULL;
}


static void*
lister(void* data)
{
	char path[512], file[1024];
	int k = 0;
	(void)data;
	while (!sStop) {
		bigtime_t start = system_time();
		struct dirent* entry;
		struct stat st;
		DIR* dir;
		sprintf(path, "%s/d%d", sRoot, k++ % DIRS);
		dir = opendir(path);
		if (dir == NULL) {
			note(LIST, start, errno, NULL, path);
			continue;
		}
		while ((entry = readdir(dir)) != NULL) {
			snprintf(file, sizeof(file), "%s/%s", path, entry->d_name);
			stat(file, &st);
		}
		closedir(dir);
		note(LIST, start, 0, NULL, path);
		snooze(10000);
	}
	return NULL;
}


static int
check(void)
{
	unsigned char* buffer = malloc(MAX_SIZE + 1);
	char path[512], file[1024];
	int d, files = 0, bad = 0;
	for (d = 0; d < DIRS; d++) {
		struct dirent* entry;
		DIR* dir;
		sprintf(path, "%s/d%d", sRoot, d);
		dir = opendir(path);
		if (dir == NULL) {
			printf("BAD %s: %s\n", path, strerror(errno));
			bad++;
			continue;
		}
		while ((entry = readdir(dir)) != NULL) {
			const char* what;
			int fd, error = 0;
			if (strcmp(entry->d_name, ".") == 0
				|| strcmp(entry->d_name, "..") == 0)
				continue;
			snprintf(file, sizeof(file), "%s/%s", path, entry->d_name);
			files++;
			if (entry->d_name[0] != 'f') {
				printf("BAD leftover %s\n", file);
				bad++;
				continue;
			}
			fd = open(file, O_RDONLY);
			what = fd < 0 ? "cannot open" : verify(fd, buffer, &error);
			if (what != NULL || error != 0) {
				printf("BAD %s: %s\n", file, what != NULL ? what : "no memory");
				bad++;
			}
			if (fd >= 0)
				close(fd);
		}
		closedir(dir);
	}
	printf("checked %d files, bad %d\n", files, bad);
	free(buffer);
	return bad != 0;
}


int
main(int argc, char** argv)
{
	pthread_t threads[11];
	int i, bad = 0;
	if (argc < 3)
		return 2;
	sRoot = argv[2];
	if (strcmp(argv[1], "check") == 0)
		return check();
	if (argc < 4)
		return 2;
	for (i = 0; i < DIRS; i++) {
		char path[512];
		sprintf(path, "%s/d%d", sRoot, i);
		mkdir(path, 0755);
	}
	for (i = 0; i < 11; i++) {
		pthread_create(&threads[i], NULL,
			i < 4 ? saver : i < 6 ? remover : i < 10 ? reader : lister,
			(void*)(addr_t)(i + 1));
	}
	sleep(atoi(argv[3]));
	sStop = 1;
	for (i = 0; i < 11; i++)
		pthread_join(threads[i], NULL);
	for (i = 0; i < OPS; i++) {
		printf("%s: done %ld, file not there %ld, no memory %ld, bad %ld, "
			"longest %ld ms\n", kNames[i], sDone[i], sMissing[i],
			sNoMemory[i], sBad[i], (long)(sLongest[i] / 1000));
		bad += sBad[i];
	}
	return bad != 0;
}
