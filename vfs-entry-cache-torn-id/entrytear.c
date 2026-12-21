/*
 * Copyright 2026, Alan Shearer, sakison@gmail.com.
 * Distributed under the terms of the MIT License.
 *
 * SPDX-License-Identifier: MIT
 */

/*	entrytear <dir> <seconds> <readers>

	One thread creates and removes <dir>/x in a loop, so that the VFS entry
	cache entry for "x" keeps changing between missing (node ID -1) and a
	real node. The reader threads stat() "x" without a pause. A correct
	lookup either finds the file or reports B_ENTRY_NOT_FOUND; anything else
	means a lookup saw a node ID that was only partly written, or one that
	did not match the entry's "missing" state.
*/

#include <errno.h>
#include <fcntl.h>
#include <pthread.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <time.h>
#include <unistd.h>


static char sPath[1024];
static volatile int sStop;
static long sCycles;
static long sCreateErrors;

struct reader {
	pthread_t	thread;
	long		found;
	long		notFound;
	long		other;
	int			firstOther;
};


static void*
creator(void* unused)
{
	while (!sStop) {
		int fd = open(sPath, O_CREAT | O_EXCL | O_WRONLY, 0644);
		if (fd < 0) {
			sCreateErrors++;
			unlink(sPath);
			continue;
		}
		close(fd);
		unlink(sPath);
		sCycles++;
	}
	return NULL;
}


static void*
reader(void* _reader)
{
	struct reader* reader = (struct reader*)_reader;
	struct stat st;

	while (!sStop) {
		if (stat(sPath, &st) == 0)
			reader->found++;
		else if (errno == ENOENT)
			reader->notFound++;
		else {
			if (reader->other++ == 0)
				reader->firstOther = errno;
		}
	}
	return NULL;
}


int
main(int argc, char** argv)
{
	if (argc != 4) {
		fprintf(stderr, "usage: %s <dir> <seconds> <readers>\n", argv[0]);
		return 1;
	}

	snprintf(sPath, sizeof(sPath), "%s/x", argv[1]);
	int seconds = atoi(argv[2]);
	int count = atoi(argv[3]);
	if (seconds <= 0 || count <= 0 || count > 64)
		return 1;
	unlink(sPath);

	struct reader* readers = calloc(count, sizeof(struct reader));
	pthread_t creatorThread;
	pthread_create(&creatorThread, NULL, creator, NULL);
	for (int i = 0; i < count; i++)
		pthread_create(&readers[i].thread, NULL, reader, &readers[i]);

	sleep(seconds);
	sStop = 1;

	pthread_join(creatorThread, NULL);
	long found = 0, notFound = 0, other = 0;
	int firstOther = 0;
	for (int i = 0; i < count; i++) {
		pthread_join(readers[i].thread, NULL);
		found += readers[i].found;
		notFound += readers[i].notFound;
		other += readers[i].other;
		if (firstOther == 0)
			firstOther = readers[i].firstOther;
	}
	unlink(sPath);

	printf("cycles %ld create errors %ld lookups %ld: found %ld, not found "
		"%ld, OTHER %ld%s%s\n", sCycles, sCreateErrors,
		found + notFound + other, found, notFound, other,
		other != 0 ? " first: " : "", other != 0 ? strerror(firstOther) : "");
	return other != 0 ? 2 : 0;
}
