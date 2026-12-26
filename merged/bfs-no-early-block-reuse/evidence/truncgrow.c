/*
 * Copyright 2026, Alan Shearer, sakison@gmail.com.
 * All rights reserved. Distributed under the terms of the MIT License.
 *
 * truncgrow <dir> <seconds>: 4 files, each with one thread writing 64 KiB
 * blocks (fsync() every 8 writes, wrapping at 16 MiB) and one thread calling
 * ftruncate() with random sizes up to 16 MiB. Counts the calls that fail,
 * by error. Also per file: one thread writing and removing an attribute of
 * up to 256 KiB, and one creating and removing a long symlink. With frees
 * held back until the log is written, an allocation that does not flush
 * and try again fails with ENOSPC on a volume that has plenty of free space.
 */

#include <errno.h>
#include <fs_attr.h>
#include <fcntl.h>
#include <pthread.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/statvfs.h>
#include <time.h>
#include <TypeConstants.h>
#include <unistd.h>

#define FILES		4
#define BLOCK		65536
#define MAX_SIZE	(16 * 1024 * 1024)

static volatile int sStop;
static int sFds[FILES];
static long sTruncCalls, sTruncEnospc, sTruncOther;
static long sWriteCalls, sWriteEnospc, sWriteOther;
static long sAttrCalls, sAttrEnospc, sAttrOther;
static long sLinkCalls, sLinkEnospc, sLinkOther;
static const char* sDir;
static int sFirstOtherError;
static pthread_mutex_t sLock = PTHREAD_MUTEX_INITIALIZER;


static void
count(long* calls, long* enospc, long* other, int error)
{
	pthread_mutex_lock(&sLock);
	(*calls)++;
	if (error == ENOSPC)
		(*enospc)++;
	else if (error != 0) {
		(*other)++;
		if (sFirstOtherError == 0)
			sFirstOtherError = error;
	}
	pthread_mutex_unlock(&sLock);
}


static void*
writer(void* arg)
{
	int fd = sFds[(long)arg];
	char* buffer = malloc(BLOCK);
	off_t pos = 0;
	int n = 0;
	memset(buffer, 'w' + (int)(long)arg, BLOCK);
	while (!sStop) {
		ssize_t written = pwrite(fd, buffer, BLOCK, pos);
		count(&sWriteCalls, &sWriteEnospc, &sWriteOther,
			written == BLOCK ? 0 : (written < 0 ? errno : EIO));
		pos += BLOCK;
		if (pos >= MAX_SIZE)
			pos = 0;
		if (++n % 8 == 0)
			fsync(fd);
	}
	free(buffer);
	return NULL;
}


static void*
truncater(void* arg)
{
	int fd = sFds[(long)arg];
	unsigned int seed = (unsigned int)time(NULL) + (unsigned int)(long)arg;
	while (!sStop) {
		off_t size = (off_t)(rand_r(&seed) % (MAX_SIZE / 4096)) * 4096;
		int status = ftruncate(fd, size);
		count(&sTruncCalls, &sTruncEnospc, &sTruncOther,
			status == 0 ? 0 : errno);
	}
	return NULL;
}


static void*
attributer(void* arg)
{
	int fd = sFds[(long)arg];
	unsigned int seed = (unsigned int)time(NULL) + 100
		+ (unsigned int)(long)arg;
	char* buffer = malloc(256 * 1024);
	memset(buffer, 0x61, 256 * 1024);
	while (!sStop) {
		size_t length = 4096 + rand_r(&seed) % (252 * 1024);
		ssize_t written = fs_write_attr(fd, "tg:big", B_RAW_TYPE, 0, buffer,
			length);
		count(&sAttrCalls, &sAttrEnospc, &sAttrOther,
			written == (ssize_t)length ? 0 : (written < 0 ? errno : EIO));
		fs_remove_attr(fd, "tg:big");
	}
	free(buffer);
	return NULL;
}


static void*
linker(void* arg)
{
	char target[1000], link[1024];
	memset(target, 0x74, sizeof(target) - 1);
	target[sizeof(target) - 1] = 0;
	snprintf(link, sizeof(link), "%s/tl%ld", sDir, (long)arg);
	while (!sStop) {
		int status = symlink(target, link);
		count(&sLinkCalls, &sLinkEnospc, &sLinkOther,
			status == 0 ? 0 : errno);
		unlink(link);
	}
	return NULL;
}


int
main(int argc, char** argv)
{
	pthread_t threads[FILES * 4];
	struct statvfs info;
	char path[1024];
	long i;
	int seconds;

	if (argc != 3) {
		fprintf(stderr, "usage: %s <dir> <seconds>\n", argv[0]);
		return 2;
	}
	seconds = atoi(argv[2]);
	sDir = argv[1];

	for (i = 0; i < FILES; i++) {
		snprintf(path, sizeof(path), "%s/tg%ld", argv[1], i);
		sFds[i] = open(path, O_RDWR | O_CREAT | O_TRUNC, 0644);
		if (sFds[i] < 0) {
			perror(path);
			return 2;
		}
	}
	if (statvfs(argv[1], &info) == 0) {
		printf("volume: %llu of %llu blocks free, block size %lu\n",
			(unsigned long long)info.f_bfree,
			(unsigned long long)info.f_blocks, info.f_bsize);
	}

	for (i = 0; i < FILES; i++) {
		pthread_create(&threads[i * 2], NULL, writer, (void*)i);
		pthread_create(&threads[FILES * 2 + i], NULL, attributer, (void*)i);
		pthread_create(&threads[FILES * 3 + i], NULL, linker, (void*)i);
		pthread_create(&threads[i * 2 + 1], NULL, truncater, (void*)i);
	}
	sleep(seconds);
	sStop = 1;
	for (i = 0; i < FILES * 4; i++)
		pthread_join(threads[i], NULL);

	if (statvfs(argv[1], &info) == 0) {
		printf("volume after: %llu of %llu blocks free\n",
			(unsigned long long)info.f_bfree,
			(unsigned long long)info.f_blocks);
	}
	for (i = 0; i < FILES; i++) {
		close(sFds[i]);
		snprintf(path, sizeof(path), "%s/tg%ld", argv[1], i);
		unlink(path);
	}

	printf("ftruncate: %ld calls, %ld ENOSPC, %ld other errors\n",
		sTruncCalls, sTruncEnospc, sTruncOther);
	printf("write: %ld calls, %ld ENOSPC, %ld other errors\n",
		sWriteCalls, sWriteEnospc, sWriteOther);
	printf("attribute: %ld calls, %ld ENOSPC, %ld other errors\n",
		sAttrCalls, sAttrEnospc, sAttrOther);
	printf("symlink: %ld calls, %ld ENOSPC, %ld other errors\n",
		sLinkCalls, sLinkEnospc, sLinkOther);
	if (sFirstOtherError != 0)
		printf("first other error: %s\n", strerror(sFirstOtherError));
	printf("RESULT %s\n", sTruncEnospc + sWriteEnospc + sTruncOther
		+ sWriteOther + sAttrEnospc + sAttrOther + sLinkEnospc + sLinkOther
		== 0 ? "PASS" : "FAIL");
	return 0;
}
