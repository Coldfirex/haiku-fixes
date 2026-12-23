/*
 * Copyright 2026, Alan Shearer, <sakison@gmail.com>.
 * Distributed under the terms of the MIT License.
 *
 * rio4k <raw device> <read|write|mix70> <threads> <seconds> [span MiB]
 * Random 4 KiB pread()/pwrite() on a raw disk device, aligned, from
 * <threads> threads (one request in flight each). Prints IOPS, MiB/s and
 * per-request latency (mean, p50, p99, max) in microseconds.
 * DESTROYS the data on the device when writing.
 */
#include <errno.h>
#include <fcntl.h>
#include <pthread.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/time.h>
#include <unistd.h>

#define BS 4096
#define MAXLAT 2000000

static int sFd;
static int sMode;	/* 0 read, 1 write, 2 70 % read */
static int64_t sBlocks;
static volatile int sStop;
static uint32_t* sLat;	/* histogram, 1 us buckets, last = overflow */
static pthread_mutex_t sLock = PTHREAD_MUTEX_INITIALIZER;

typedef struct {
	uint64_t ops, errors, sum, max;
	unsigned seed;
} worker_t;

static int64_t
now_us(void)
{
	struct timeval tv;
	gettimeofday(&tv, NULL);
	return (int64_t)tv.tv_sec * 1000000 + tv.tv_usec;
}

static void*
worker(void* arg)
{
	worker_t* w = arg;
	char* buf;
	uint32_t* lat = calloc(MAXLAT + 1, sizeof(uint32_t));
	if (posix_memalign((void**)&buf, BS, BS) != 0 || lat == NULL)
		return NULL;
	memset(buf, 0x5a, BS);
	while (!sStop) {
		int64_t block = (((int64_t)rand_r(&w->seed) << 16)
			^ rand_r(&w->seed)) % sBlocks;
		int write = sMode == 1 || (sMode == 2 && rand_r(&w->seed) % 10 >= 7);
		int64_t t0 = now_us();
		ssize_t n = write ? pwrite(sFd, buf, BS, block * BS)
			: pread(sFd, buf, BS, block * BS);
		int64_t d = now_us() - t0;
		if (n != BS)
			w->errors++;
		w->ops++;
		w->sum += d;
		if ((uint64_t)d > w->max)
			w->max = d;
		lat[d < MAXLAT ? d : MAXLAT]++;
	}
	pthread_mutex_lock(&sLock);
	for (int i = 0; i <= MAXLAT; i++)
		sLat[i] += lat[i];
	pthread_mutex_unlock(&sLock);
	free(lat);
	free(buf);
	return NULL;
}

static int64_t
percentile(uint64_t total, double p)
{
	uint64_t want = (uint64_t)(total * p), seen = 0;
	for (int i = 0; i <= MAXLAT; i++) {
		seen += sLat[i];
		if (seen > want)
			return i;
	}
	return MAXLAT;
}

int
main(int argc, char** argv)
{
	if (argc < 5) {
		fprintf(stderr, "usage: %s <raw device> <read|write|mix70> <threads>"
			" <seconds> [span MiB]\n", argv[0]);
		return 1;
	}
	sMode = strcmp(argv[2], "read") == 0 ? 0
		: strcmp(argv[2], "write") == 0 ? 1 : 2;
	int threads = atoi(argv[3]), seconds = atoi(argv[4]);
	int64_t span = argc > 5 ? atoll(argv[5]) : 2048;
	sFd = open(argv[1], sMode == 0 ? O_RDONLY : O_RDWR);
	if (sFd < 0) {
		perror(argv[1]);
		return 1;
	}
	sBlocks = span * 1024 * 1024 / BS;
	sLat = calloc(MAXLAT + 1, sizeof(uint32_t));
	worker_t* w = calloc(threads, sizeof(worker_t));
	pthread_t* t = calloc(threads, sizeof(pthread_t));
	for (int i = 0; i < threads; i++) {
		w[i].seed = 12345 + i * 7919;
		pthread_create(&t[i], NULL, worker, &w[i]);
	}
	sleep(seconds);
	sStop = 1;
	uint64_t ops = 0, errors = 0, sum = 0, max = 0;
	for (int i = 0; i < threads; i++) {
		pthread_join(t[i], NULL);
		ops += w[i].ops;
		errors += w[i].errors;
		sum += w[i].sum;
		if (w[i].max > max)
			max = w[i].max;
	}
	printf("%s %s threads %d %ds: %llu ops, %.0f IOPS, %.2f MiB/s, lat us"
		" mean %.0f p50 %lld p99 %lld max %llu, errors %llu\n", argv[1],
		argv[2], threads, seconds, (unsigned long long)ops,
		(double)ops / seconds, (double)ops * BS / seconds / 1048576,
		ops ? (double)sum / ops : 0, (long long)percentile(ops, 0.5),
		(long long)percentile(ops, 0.99), (unsigned long long)max,
		(unsigned long long)errors);
	close(sFd);
	return errors != 0;
}
