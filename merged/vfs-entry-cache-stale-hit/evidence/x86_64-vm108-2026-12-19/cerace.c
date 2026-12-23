/*
 * cerace <dir> <seconds>: threads race to create the same few names with
 * O_CREAT | O_EXCL and unlink them, while others open the names. Every
 * error other than EEXIST (create) or ENOENT (open, unlink) is counted:
 * bfs_create() cached an unset ID for a lost create race, which made a
 * concurrent open() fail with B_ERROR.
 */
#include <OS.h>
#include <errno.h>
#include <fcntl.h>
#include <pthread.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include <unistd.h>

#define NAMES	4
#define CREATORS	4
#define OPENERS	2

static const char* sDir;
static volatile int sStop;
static long sOps, sBad;
static long sGeneral, sBusy, sBadData, sOther;
static pthread_mutex_t sLock = PTHREAD_MUTEX_INITIALIZER;

static void
bad(const char* what, int error)
{
	pthread_mutex_lock(&sLock);
	if (error != EBUSY && sBad - sBusy < 40)
		printf("BAD %s: %s (%d)\n", what, strerror(error), error);
	sBad++;
	if (error == B_ERROR)
		sGeneral++;
	else if (error == EBUSY)
		sBusy++;
	else if (error == B_BAD_DATA)
		sBadData++;
	else
		sOther++;
	pthread_mutex_unlock(&sLock);
}

static void*
creator(void* arg)
{
	unsigned seed = (unsigned)(size_t)arg;
	char path[1024];
	long ops = 0;
	while (!sStop) {
		snprintf(path, sizeof(path), "%s/n%d", sDir, rand_r(&seed) % NAMES);
		int fd = open(path, O_CREAT | O_EXCL | O_WRONLY, 0644);
		if (fd >= 0) {
			close(fd);
			if (unlink(path) != 0 && errno != ENOENT)
				bad("unlink", errno);
		} else if (errno != EEXIST)
			bad("create", errno);
		ops++;
	}
	__sync_fetch_and_add(&sOps, ops);
	return NULL;
}

static void*
opener(void* arg)
{
	unsigned seed = (unsigned)(size_t)arg;
	char path[1024];
	long ops = 0;
	while (!sStop) {
		snprintf(path, sizeof(path), "%s/n%d", sDir, rand_r(&seed) % NAMES);
		int fd = open(path, O_RDONLY);
		if (fd >= 0)
			close(fd);
		else if (errno != ENOENT)
			bad("open", errno);
		ops++;
	}
	__sync_fetch_and_add(&sOps, ops);
	return NULL;
}

int
main(int argc, char** argv)
{
	if (argc != 3) {
		fprintf(stderr, "usage: %s <dir> <seconds>\n", argv[0]);
		return 2;
	}
	sDir = argv[1];
	pthread_t threads[CREATORS + OPENERS];
	for (int i = 0; i < CREATORS + OPENERS; i++) {
		pthread_create(&threads[i], NULL, i < CREATORS ? creator : opener,
			(void*)(size_t)(i + 1));
	}
	sleep(atoi(argv[2]));
	sStop = 1;
	for (int i = 0; i < CREATORS + OPENERS; i++)
		pthread_join(threads[i], NULL);
	printf("CERACE ops %ld bad %ld general %ld busy %ld baddata %ld other %ld\n",
		sOps, sBad, sGeneral, sBusy, sBadData, sOther);
	return 0;
}
