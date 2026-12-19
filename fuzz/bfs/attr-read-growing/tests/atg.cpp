/*
 * Copyright 2026, Alan Shearer, sakison@gmail.com.
 * SPDX-License-Identifier: MIT
 */


/*!	Grows an attribute over blocks that held other data just before, while
	other threads read it.

	Usage: atg DIR [SECONDS]

	First 1 GiB of 0x02 is written to a file, synced and deleted. Then each
	round removes the attribute and appends one byte value to it in 64 KiB
	writes until it is 32 MiB long; the value alternates between 0xaa and
	0x55, so blocks reused from the round before hold the other one.
	Meanwhile 3 threads read 64 KiB ranges below the size that fs_stat_attr()
	reports, three times out of four the last 64 KiB, at random otherwise.

	Wrong read: a read during a round returned a byte other than that round's
	value. It is counted by what came back: the previous round's value, the
	fill byte, zeros, or anything else.
*/


#include <fcntl.h>
#include <pthread.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include <unistd.h>

#include <fs_attr.h>
#include <TypeConstants.h>


static const off_t kAttrSize = 32 * 1024 * 1024;
static const size_t kChunk = 64 * 1024;
static const int kReaders = 3;
static const char* kName = "atg:data";

static const unsigned char kOldByte = 0x02;
	// what the initial fill leaves in the free space
static volatile unsigned char sValue = 0xaa;
	// the byte of the current round; it alternates with 0x55

static int sFile;
static volatile bool sGrowing;
static volatile int sRound;
static volatile bool sStop;
static long sReads, sWrongReads, sShortReads, sPrevious, sFill, sZero, sOther;
static pthread_mutex_t sLock = PTHREAD_MUTEX_INITIALIZER;


static void*
reader(void* _seed)
{
	unsigned int seed = (unsigned int)(long)_seed;
	unsigned char* buffer = (unsigned char*)malloc(kChunk);
	while (!sStop) {
		if (!sGrowing) {
			usleep(1000);
			continue;
		}
		int round = sRound;
		unsigned char value = sValue;
		struct attr_info info;
		if (fs_stat_attr(sFile, kName, &info) != 0 || info.size < (off_t)kChunk)
			continue;
		off_t pos = ((off_t)rand_r(&seed) * 4096) % (info.size - kChunk + 1);
		pos &= ~(off_t)4095;
		if (rand_r(&seed) % 4 != 0) {
			// mostly the newest part, where a growing write leaves the gap
			pos = info.size - kChunk;
		}
		ssize_t bytes = fs_read_attr(sFile, kName, B_RAW_TYPE, pos, buffer,
			kChunk);
		unsigned char previous = value == 0xaa ? 0x55 : 0xaa;
		long wrong = 0, prev = 0, fill = 0, zero = 0, other = 0;
		for (ssize_t i = 0; i < bytes; i++) {
			if (buffer[i] == value)
				continue;
			wrong++;
			if (buffer[i] == previous)
				prev++;
			else if (buffer[i] == kOldByte)
				fill++;
			else if (buffer[i] == 0)
				zero++;
			else
				other++;
		}
		pthread_mutex_lock(&sLock);
		sReads++;
		if (wrong > 0 && sGrowing && round == sRound) {
			sWrongReads++;
			sPrevious += prev > 0;
			sFill += fill > 0;
			sZero += zero > 0;
			sOther += other > 0;
		}
		if (bytes < (ssize_t)kChunk)
			sShortReads++;
		pthread_mutex_unlock(&sLock);
	}
	free(buffer);
	return NULL;
}


static bool
fill_old(const char* dir, unsigned char* buffer)
{
	char path[1024];
	snprintf(path, sizeof(path), "%s/atg-fill", dir);
	int fd = open(path, O_WRONLY | O_CREAT | O_TRUNC, 0644);
	if (fd < 0)
		return false;
	memset(buffer, kOldByte, kChunk);
	for (off_t done = 0; done < 1024 * 1024 * 1024LL; done += kChunk) {
		if (write(fd, buffer, kChunk) != (ssize_t)kChunk) {
			close(fd);
			return false;
		}
	}
	fsync(fd);
	close(fd);
	unlink(path);
	sync();
	return true;
}


int
main(int argc, char** argv)
{
	if (argc < 2) {
		fprintf(stderr, "usage: %s DIR [SECONDS]\n", argv[0]);
		return 2;
	}
	const char* dir = argv[1];
	int seconds = argc > 2 ? atoi(argv[2]) : 60;

	char path[1024];
	snprintf(path, sizeof(path), "%s/atg-target", dir);
	sFile = open(path, O_RDWR | O_CREAT | O_TRUNC, 0644);
	if (sFile < 0) {
		perror("open");
		return 2;
	}

	unsigned char* buffer = (unsigned char*)malloc(kChunk);
	pthread_t threads[kReaders];
	for (int i = 0; i < kReaders; i++)
		pthread_create(&threads[i], NULL, reader, (void*)(long)(i + 1));

	if (!fill_old(dir, buffer)) {
		fprintf(stderr, "fill failed\n");
		return 2;
	}

	time_t end = time(NULL) + seconds;
	int rounds = 0;
	while (time(NULL) < end) {
		fs_remove_attr(sFile, kName);
		sValue = sValue == 0xaa ? 0x55 : 0xaa;
		sRound++;
		memset(buffer, sValue, kChunk);
		sGrowing = true;
		for (off_t pos = 0; pos < kAttrSize; pos += kChunk) {
			if (fs_write_attr(sFile, kName, B_RAW_TYPE, pos, buffer, kChunk)
					!= (ssize_t)kChunk) {
				perror("fs_write_attr");
				sStop = true;
				break;
			}
		}
		sGrowing = false;
		rounds++;
	}
	sStop = true;
	for (int i = 0; i < kReaders; i++)
		pthread_join(threads[i], NULL);
	fs_remove_attr(sFile, kName);
	close(sFile);
	unlink(path);

	printf("rounds %d, reads %ld, wrong reads %ld (previous round %ld, fill %ld, "
		"zero %ld, other %ld), short reads %ld\n", rounds, sReads, sWrongReads,
		sPrevious, sFill, sZero, sOther, sShortReads);
	return sWrongReads != 0 ? 1 : 0;
}
