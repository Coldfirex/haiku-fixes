/*
 * trfs.c <dir> <seconds> [files]: fsync() and msync(MS_SYNC) while the same
 * files are cut and grown again. Per file: a writer thread (pwrite of 64 KiB
 * at random offsets below 8 MiB, fsync() every 8 writes, and every 32 writes a
 * write through a shared mapping of the first 1 MiB plus msync(MS_SYNC)), and
 * a truncate thread (ftruncate() to a random size every 1-5 ms). On a disk
 * that works, none of these calls may fail: a page that was cut away while it
 * was written is no error. Prints the counts and every errno seen.
 * With TRFS_OTRUNC=1 in the environment the truncate thread instead opens the
 * file with O_TRUNC (every other time with O_CREAT as well) and closes it, and
 * the writer leaves out the mapping (the cut to 0 would fault it).
 */
#include <errno.h>
#include <fcntl.h>
#include <pthread.h>
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/mman.h>
#include <time.h>
#include <unistd.h>

#define MAX_FILES	16
#define FILE_RANGE	(8 * 1024 * 1024)
#define CHUNK		(64 * 1024)
#define MAP_SIZE	(1024 * 1024)

static volatile int sStop;
static int sFds[MAX_FILES];
static char sPaths[MAX_FILES][1024];
static int sOpenTrunc;
static long sWrites, sFsyncs, sMsyncs, sTruncates;
static long sErrors[4];
static int sFirstErrno[4];
static long sShortWrites, sFailedWrites;
static ssize_t sShortestWrite = CHUNK;
static pthread_mutex_t sLock = PTHREAD_MUTEX_INITIALIZER;
static const char* kNames[4] = { "write", "fsync", "msync", "ftruncate" };


static void
count(long* counter, int failedKind, int error)
{
	pthread_mutex_lock(&sLock);
	if (failedKind < 0)
		(*counter)++;
	else {
		if (sErrors[failedKind]++ < 5) {
			fprintf(stderr, "%s failed: %s\n", kNames[failedKind],
				strerror(error));
		}
		if (sFirstErrno[failedKind] == 0)
			sFirstErrno[failedKind] = error;
	}
	pthread_mutex_unlock(&sLock);
}


static void*
writer(void* data)
{
	int fd = sFds[(long)data];
	unsigned seed = (unsigned)(long)data * 7919 + 1;
	char* buffer = malloc(CHUNK);
	long n = 0;
	memset(buffer, 'a' + (int)(long)data, CHUNK);

	while (!sStop) {
		off_t offset = (off_t)(rand_r(&seed) % (FILE_RANGE / CHUNK)) * CHUNK;
		errno = 0;
		ssize_t written = pwrite(fd, buffer, CHUNK, offset);
		int error = errno;
		if (written == CHUNK)
			count(&sWrites, -1, 0);
		else {
			pthread_mutex_lock(&sLock);
			if (written >= 0) {
				sShortWrites++;
				if (written < sShortestWrite)
					sShortestWrite = written;
			} else
				sFailedWrites++;
			pthread_mutex_unlock(&sLock);
			count(NULL, 0, error);
		}

		n++;
		if (n % 8 == 0) {
			if (fsync(fd) == 0)
				count(&sFsyncs, -1, 0);
			else
				count(NULL, 1, errno);
		}
		if (n % 32 == 0 && !sOpenTrunc) {
			// make sure the mapped range exists, then write through it
			if (ftruncate(fd, MAP_SIZE + FILE_RANGE / 2) != 0)
				count(NULL, 3, errno);
			char* map = mmap(NULL, MAP_SIZE, PROT_READ | PROT_WRITE,
				MAP_SHARED, fd, 0);
			if (map == MAP_FAILED) {
				count(NULL, 2, errno);
				continue;
			}
			memset(map + (rand_r(&seed) % (MAP_SIZE / 4096)) * 4096, 'm',
				4096);
			if (msync(map, MAP_SIZE, MS_SYNC) == 0)
				count(&sMsyncs, -1, 0);
			else
				count(NULL, 2, errno);
			munmap(map, MAP_SIZE);
		}
	}
	free(buffer);
	return NULL;
}


static void*
truncater(void* data)
{
	int fd = sFds[(long)data];
	unsigned seed = (unsigned)(long)data * 104729 + 3;

	while (!sStop) {
		off_t size = (off_t)(rand_r(&seed) % FILE_RANGE);
		// never below the mapped range: the writer's mapping would fault
		if (size < MAP_SIZE)
			size = MAP_SIZE;
		if (sOpenTrunc) {
			int flags = O_WRONLY | O_TRUNC | ((rand_r(&seed) & 1) ? O_CREAT : 0);
			int tfd = open(sPaths[(long)data], flags, 0644);
			if (tfd >= 0) {
				close(tfd);
				count(&sTruncates, -1, 0);
			} else
				count(NULL, 3, errno);
		} else if (ftruncate(fd, size) == 0)
			count(&sTruncates, -1, 0);
		else
			count(NULL, 3, errno);
		usleep(1000 + rand_r(&seed) % 4000);
	}
	return NULL;
}


int
main(int argc, char** argv)
{
	if (argc != 3 && argc != 4) {
		fprintf(stderr, "usage: %s <dir> <seconds> [files]\n", argv[0]);
		return 2;
	}
	int seconds = atoi(argv[2]);
	int files = argc == 4 ? atoi(argv[3]) : 4;
	if (files < 1 || files > MAX_FILES)
		files = 4;

	const char* ot = getenv("TRFS_OTRUNC");
	sOpenTrunc = ot != NULL && atoi(ot) != 0;
	if (sOpenTrunc)
		printf("mode: open(O_TRUNC) instead of ftruncate()\n");

	pthread_t threads[2 * MAX_FILES];
	for (long i = 0; i < files; i++) {
		char* path = sPaths[i];
		snprintf(path, sizeof(sPaths[i]), "%s/trfs%ld", argv[1], i);
		sFds[i] = open(path, O_RDWR | O_CREAT | O_TRUNC, 0644);
		if (sFds[i] < 0 || ftruncate(sFds[i], MAP_SIZE) != 0) {
			perror(path);
			return 1;
		}
		pthread_create(&threads[2 * i], NULL, writer, (void*)i);
		pthread_create(&threads[2 * i + 1], NULL, truncater, (void*)i);
	}

	sleep(seconds);
	sStop = 1;
	for (int i = 0; i < 2 * files; i++)
		pthread_join(threads[i], NULL);

	long errors = 0;
	for (int k = 0; k < 4; k++)
		errors += sErrors[k];
	printf("trfs %d s, %d files: writes %ld, fsync %ld, msync %ld, ftruncate "
		"%ld; errors: write %ld, fsync %ld, msync %ld, ftruncate %ld\n",
		seconds, files, sWrites, sFsyncs, sMsyncs, sTruncates, sErrors[0],
		sErrors[1], sErrors[2], sErrors[3]);
	printf("write errors split: %ld short (returned 0 to %d bytes, shortest %ld), %ld failed (-1)\n",
		sShortWrites, CHUNK - 1, sShortWrites != 0 ? (long)sShortestWrite : 0L,
		sFailedWrites);
	for (int k = 0; k < 4; k++) {
		if (sFirstErrno[k] != 0)
			printf("first %s error: %s\n", kNames[k],
				strerror(sFirstErrno[k]));
	}
	return errors == 0 ? 0 : 1;
}
