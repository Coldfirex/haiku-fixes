/*
 * Copyright 2026, Alan Shearer.
 * SPDX-License-Identifier: MIT
 *
 * stalecrash: does a file written shortly before a crash come back with
 * the data of a file that was deleted before it?
 *
 *   stalecrash prep <dir> <MiB>    write <MiB> of SECRET blocks, fsync, delete,
 *                                  sync: the free space now holds SECRET data
 *   stalecrash run <dir> <s> [ms] [keep] [tick] [pause]
 *                                  write files of NEWDATA (no fsync), one
 *                                  every <ms>, delete all but the last <keep>
 *                                  (0: none), fsync a small "tick" file every
 *                                  <tick> files and then wait <pause> ms,
 *                                  until killed or <s> are over
 *   stalecrash check <dir>         after the crash: classify every 512-byte
 *                                  sector of every file as NEWDATA, zero,
 *                                  SECRET or other; exit 2 if any is SECRET
 *
 * Without a crash every sector is NEWDATA. After a crash a sector may be
 * zero (a hole, or not written) and, if the file system orders data before
 * the metadata that makes it part of a file, never SECRET.
 */

#include <dirent.h>
#include <errno.h>
#include <fcntl.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include <unistd.h>

#define SECTOR 512
#define CHUNK (256 * 1024)
#define KEEP 64

static const char kSecret[] = "SECRET-DELETED-DATA!";
static const char kNew[] = "NEWDATA:";

static void
fill(char* buffer, size_t size, const char* tag, unsigned file)
{
	char sector[SECTOR];
	size_t i;
	int n = snprintf(sector, sizeof(sector), "%s%08u:", tag, file);
	for (i = n; i < SECTOR; i++)
		sector[i] = tag[i % strlen(tag)];
	for (i = 0; i < size; i += SECTOR)
		memcpy(buffer + i, sector, SECTOR);
}

static int
prep(const char* dir, long mib)
{
	char path[1024], *buffer = malloc(CHUNK);
	long i;
	int fd;
	snprintf(path, sizeof(path), "%s/secret", dir);
	fd = open(path, O_WRONLY | O_CREAT | O_TRUNC, 0644);
	if (fd < 0 || buffer == NULL) {
		perror("prep");
		return 1;
	}
	fill(buffer, CHUNK, kSecret, 0);
	for (i = 0; i < mib * (1024 * 1024 / CHUNK); i++) {
		if (write(fd, buffer, CHUNK) != CHUNK) {
			perror("prep write");
			return 1;
		}
	}
	if (fsync(fd) != 0 || close(fd) != 0 || unlink(path) != 0) {
		perror("prep fsync/close/unlink");
		return 1;
	}
	sync();
	printf("prep: %ld MiB of SECRET written, synced, deleted, synced\n", mib);
	return 0;
}

static int
run(const char* dir, long seconds, long delayMs, unsigned keep,
	unsigned tick, long pauseMs)
{
	char path[1024], *buffer = malloc(4 * 1024 * 1024);
	time_t end = time(NULL) + seconds;
	unsigned file, errors = 0;
	srand((unsigned)time(NULL) ^ (unsigned)getpid());
	for (file = 1; time(NULL) < end; file++) {
		size_t size = (size_t)(16 + rand() % 4080) * 1024;
		int fd;
		snprintf(path, sizeof(path), "%s/f%08u", dir, file);
		fd = open(path, O_WRONLY | O_CREAT | O_TRUNC, 0644);
		if (fd < 0) {
			perror("run open");
			return 1;
		}
		fill(buffer, size, kNew, file);
		if (write(fd, buffer, size) != (ssize_t)size && errors++ == 0)
			perror("run write");
		close(fd);
		if (keep != 0 && file > keep) {
			snprintf(path, sizeof(path), "%s/f%08u", dir, file - keep);
			unlink(path);
		}
		if (file % 50 == 0) {
			printf("run: %u files, %u write errors\n", file, errors);
			fflush(stdout);
		}
		if (tick != 0 && file % tick == 0) {
			/* another program's fsync(): on BFS it commits the whole
			   journal, so also the metadata of the files above */
			snprintf(path, sizeof(path), "%s/tick", dir);
			fd = open(path, O_WRONLY | O_CREAT | O_TRUNC, 0644);
			if (fd >= 0) {
				write(fd, "tick\n", 5);
				fsync(fd);
				close(fd);
			}
			/* then pause: after 2 s without a change the block cache
			   reports the transaction idle, and BFS writes its log */
			if (pauseMs > 0)
				usleep(pauseMs * 1000);
		}
		if (delayMs > 0)
			usleep(delayMs * 1000);
	}
	printf("run: done, %u files\n", file - 1);
	return 0;
}

static int
check(const char* dir)
{
	DIR* d = opendir(dir);
	struct dirent* entry;
	char sector[SECTOR], zero[SECTOR], path[1024];
	long long total[4] = { 0, 0, 0, 0 };
	int files = 0, badFiles = 0;
	if (d == NULL) {
		perror("check opendir");
		return 1;
	}
	memset(zero, 0, sizeof(zero));
	while ((entry = readdir(d)) != NULL) {
		long long count[4] = { 0, 0, 0, 0 };
			/* NEWDATA, zero, SECRET, other */
		long long firstSecret = -1;
		long long offset = 0;
		ssize_t got;
		int fd;
		if (entry->d_name[0] != 'f')
			continue;
		snprintf(path, sizeof(path), "%s/%s", dir, entry->d_name);
		fd = open(path, O_RDONLY);
		if (fd < 0) {
			printf("%s: open: %s\n", entry->d_name, strerror(errno));
			continue;
		}
		files++;
		while ((got = read(fd, sector, SECTOR)) > 0) {
			int kind;
			if (got == SECTOR && memcmp(sector, kNew, strlen(kNew)) == 0)
				kind = 0;
			else if (memcmp(sector, zero, got) == 0)
				kind = 1;
			else if (memcmp(sector, kSecret, strlen(kSecret)) == 0)
				kind = 2;
			else
				kind = 3;
			if (kind == 2 && firstSecret < 0)
				firstSecret = offset;
			count[kind]++;
			offset += got;
		}
		if (got < 0)
			printf("%s: read: %s\n", entry->d_name, strerror(errno));
		close(fd);
		if (count[1] || count[2] || count[3]) {
			printf("%s: size %lld: new %lld zero %lld SECRET %lld other %lld",
				entry->d_name, offset, count[0], count[1], count[2],
				count[3]);
			if (firstSecret >= 0)
				printf(" (first SECRET at %lld)", firstSecret);
			printf("\n");
		}
		if (count[2])
			badFiles++;
		for (got = 0; got < 4; got++)
			total[got] += count[got];
	}
	closedir(d);
	printf("check: %d files, sectors: new %lld zero %lld SECRET %lld "
		"other %lld; files with SECRET data: %d\n", files, total[0],
		total[1], total[2], total[3], badFiles);
	return total[2] ? 2 : 0;
}

int
main(int argc, char** argv)
{
	if (argc == 4 && strcmp(argv[1], "prep") == 0)
		return prep(argv[2], atol(argv[3]));
	if (argc >= 4 && argc <= 8 && strcmp(argv[1], "run") == 0)
		return run(argv[2], atol(argv[3]), argc > 4 ? atol(argv[4]) : 0,
			argc > 5 ? (unsigned)atol(argv[5]) : KEEP,
			argc > 6 ? (unsigned)atol(argv[6]) : 0,
			argc > 7 ? atol(argv[7]) : 0);
	if (argc == 3 && strcmp(argv[1], "check") == 0)
		return check(argv[2]);
	fprintf(stderr, "usage: %s prep <dir> <MiB> | "
		"run <dir> <s> [ms] [keep] [tick] [pause] | check <dir>\n", argv[0]);
	return 1;
}
