/*
 * Copyright 2026, Alan Shearer, sakison@gmail.com.
 * SPDX-License-Identifier: MIT
 */


/*!	Grows a file with ftruncate() over blocks that held 0x02 just before,
	while other threads read the new part and write into it.

	Usage: ftg DIR [SECONDS]

	Wrong read: a read of the new part returned 0x02, the old contents of the
	blocks, instead of zeros or what the writer stored.
	Lost write: the writer stored 0x55 in the new part once it saw the new
	size, and after ftruncate() had returned the place held something else.
*/


#include <fcntl.h>
#include <pthread.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <time.h>
#include <unistd.h>


static const off_t kGrowSize = 128 * 1024 * 1024;
static const size_t kChunk = 1024 * 1024;
static const size_t kReadSize = 64 * 1024;
static const size_t kWriteSize = 4096;
static const int kReaders = 3;
static const int kMaxWrites = 256;

static const unsigned char kOldByte = 0x02;
static const unsigned char kWriteByte = 0x55;

static int sFile;
static volatile int sRound;
static volatile bool sGrowing;
static volatile bool sStop;
static long sReads, sWrongReads, sWrites, sLostWrites;
static pthread_mutex_t sLock = PTHREAD_MUTEX_INITIALIZER;
static pthread_rwlock_t sPhaseLock = PTHREAD_RWLOCK_INITIALIZER;
	// held for writing while the old bytes are put back between rounds


static void*
grower(void*)
{
	if (ftruncate(sFile, kGrowSize) != 0) {
		perror("ftruncate");
		exit(2);
	}
	sGrowing = false;
	return NULL;
}


static void*
reader(void* data)
{
	unsigned int seed = (unsigned int)(long)data + 7;
	unsigned char* buffer = (unsigned char*)malloc(kReadSize);
	while (!sStop) {
		pthread_rwlock_rdlock(&sPhaseLock);
		if (!sGrowing) {
			pthread_rwlock_unlock(&sPhaseLock);
			usleep(100);
			continue;
		}
		struct stat st;
		if (fstat(sFile, &st) != 0 || st.st_size < (off_t)kReadSize) {
			pthread_rwlock_unlock(&sPhaseLock);
			continue;
		}
		off_t offset = (off_t)(rand_r(&seed) % (st.st_size / kReadSize))
			* kReadSize;
		ssize_t bytes = pread(sFile, buffer, kReadSize, offset);
		pthread_rwlock_unlock(&sPhaseLock);
		if (bytes < 0)
			continue;
		bool wrong = false;
		for (ssize_t i = 0; i < bytes; i++) {
			if (buffer[i] == kOldByte) {
				wrong = true;
				break;
			}
		}
		pthread_mutex_lock(&sLock);
		sReads++;
		if (wrong && sWrongReads++ < 5) {
			printf("round %d: read at %lld returned old bytes (0x02)\n",
				sRound, (long long)offset);
		}
		pthread_mutex_unlock(&sLock);
	}
	free(buffer);
	return NULL;
}


int
main(int argc, char** argv)
{
	if (argc < 2) {
		fprintf(stderr, "usage: ftg DIR [SECONDS]\n");
		return 2;
	}
	int seconds = argc > 2 ? atoi(argv[2]) : 60;

	char path[1024];
	snprintf(path, sizeof(path), "%s/ftg.XXXXXX", argv[1]);
	sFile = mkstemp(path);
	if (sFile < 0) {
		perror("mkstemp");
		return 2;
	}
	unlink(path);

	unsigned char* old = (unsigned char*)malloc(kChunk);
	memset(old, kOldByte, kChunk);
	unsigned char* pattern = (unsigned char*)malloc(kWriteSize);
	memset(pattern, kWriteByte, kWriteSize);
	unsigned char* check = (unsigned char*)malloc(kWriteSize);
	off_t* written = new off_t[kMaxWrites];

	pthread_t readers[kReaders];
	for (long i = 0; i < kReaders; i++)
		pthread_create(&readers[i], NULL, reader, (void*)i);

	unsigned int seed = 1;
	time_t end = time(NULL) + seconds;
	int rounds = 0;
	while (time(NULL) < end) {
		// leave 0x02 in the blocks the next growth gets
		pthread_rwlock_wrlock(&sPhaseLock);
		for (off_t offset = 0; offset < kGrowSize; offset += kChunk) {
			if (pwrite(sFile, old, kChunk, offset) != (ssize_t)kChunk) {
				perror("pwrite old");
				return 2;
			}
		}
		fsync(sFile);
		if (ftruncate(sFile, 0) != 0) {
			perror("ftruncate 0");
			return 2;
		}
		fsync(sFile);

		sRound = ++rounds;
		sGrowing = true;
		pthread_rwlock_unlock(&sPhaseLock);
		pthread_t growerThread;
		pthread_create(&growerThread, NULL, grower, NULL);

		// write into the new part as soon as the size shows it
		int count = 0;
		while (sGrowing && count < kMaxWrites) {
			struct stat st;
			if (fstat(sFile, &st) != 0 || st.st_size < kGrowSize) {
				usleep(50);
				continue;
			}
			off_t offset = (off_t)(rand_r(&seed)
				% (kGrowSize / kWriteSize)) * kWriteSize;
			if (pwrite(sFile, pattern, kWriteSize, offset)
					!= (ssize_t)kWriteSize) {
				perror("pwrite pattern");
				return 2;
			}
			written[count++] = offset;
			usleep(200);
		}
		pthread_join(growerThread, NULL);

		for (int i = 0; i < count; i++) {
			if (pread(sFile, check, kWriteSize, written[i])
					!= (ssize_t)kWriteSize
				|| memcmp(check, pattern, kWriteSize) != 0) {
				if (sLostWrites++ < 5) {
					printf("round %d: write at %lld lost (first byte %#x)\n",
						rounds, (long long)written[i], check[0]);
				}
			}
		}
		sWrites += count;
	}

	sStop = true;
	for (int i = 0; i < kReaders; i++)
		pthread_join(readers[i], NULL);

	printf("rounds %d, reads %ld, wrong reads %ld, writes %ld, lost writes "
		"%ld\n", rounds, sReads, sWrongReads, sWrites, sLostWrites);
	return sWrongReads == 0 && sLostWrites == 0 ? 0 : 1;
}
