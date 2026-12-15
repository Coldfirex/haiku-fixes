/*
 * mtxbench: contended user-mutex throughput.
 *
 * mtxbench <mode> <threads> <secs> [work_in_ns [work_out_ns]]
 *   mutex   pthread_mutex lock, work_in, unlock, work_out
 *   malloc  malloc(16..1024) + free
 *   rwlock  pthread_rwlock, 1 in 8 operations a write lock
 *   cond    threads pass a token round a ring with one mutex + condvar
 *           (broadcast; each waits for its turn)
 * Prints total operations per second.
 */
#include <pthread.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

#include <OS.h>


static const char* sMode;
static int sThreads;
static long sWorkIn = 0, sWorkOut = 200;
static volatile bool sStop;
static pthread_mutex_t sMutex = PTHREAD_MUTEX_INITIALIZER;
static pthread_rwlock_t sRWLock = PTHREAD_RWLOCK_INITIALIZER;
static pthread_cond_t sCond = PTHREAD_COND_INITIALIZER;
static int sTurn;
static long sShared;
static long sCount[256];


static void
work(long ns)
{
	if (ns <= 0)
		return;
	bigtime_t until = system_time() + (ns + 999) / 1000;
	if (ns < 1000) {
		// short: spin a calibrated-ish loop
		for (volatile long i = 0; i < ns / 2; i++)
			;
		return;
	}
	while (system_time() < until)
		;
}


static void*
runner(void* arg)
{
	long index = (long)arg;
	long n = 0;
	unsigned seed = index * 7919 + 1;
	if (strcmp(sMode, "mutex") == 0) {
		while (!sStop) {
			pthread_mutex_lock(&sMutex);
			sShared++;
			work(sWorkIn);
			pthread_mutex_unlock(&sMutex);
			work(sWorkOut);
			n++;
		}
	} else if (strcmp(sMode, "malloc") == 0) {
		while (!sStop) {
			seed = seed * 1103515245 + 12345;
			void* p = malloc(16 + (seed >> 8) % 1009);
			((char*)p)[0] = 1;
			free(p);
			n++;
		}
	} else if (strcmp(sMode, "rwlock") == 0) {
		while (!sStop) {
			if ((n & 7) == 0) {
				pthread_rwlock_wrlock(&sRWLock);
				sShared++;
			} else
				pthread_rwlock_rdlock(&sRWLock);
			work(sWorkIn);
			pthread_rwlock_unlock(&sRWLock);
			work(sWorkOut);
			n++;
		}
	} else if (strcmp(sMode, "cond") == 0) {
		pthread_mutex_lock(&sMutex);
		while (!sStop) {
			while (sTurn != index && !sStop)
				pthread_cond_wait(&sCond, &sMutex);
			sTurn = (index + 1) % sThreads;
			pthread_cond_broadcast(&sCond);
			n++;
		}
		pthread_mutex_unlock(&sMutex);
	}
	sCount[index] = n;
	return NULL;
}


int
main(int argc, char** argv)
{
	if (argc < 4) {
		fprintf(stderr, "usage: %s mutex|malloc|rwlock|cond threads secs "
			"[work_in_ns [work_out_ns]]\n", argv[0]);
		return 1;
	}
	sMode = argv[1];
	sThreads = atoi(argv[2]);
	int secs = atoi(argv[3]);
	if (argc > 4)
		sWorkIn = atol(argv[4]);
	if (argc > 5)
		sWorkOut = atol(argv[5]);
	if (sThreads < 1 || sThreads > 256)
		return 1;

	pthread_t threads[256];
	bigtime_t start = system_time();
	for (long i = 0; i < sThreads; i++)
		pthread_create(&threads[i], NULL, runner, (void*)i);
	sleep(secs);
	sStop = true;
	pthread_mutex_lock(&sMutex);
	pthread_cond_broadcast(&sCond);
	pthread_mutex_unlock(&sMutex);
	long total = 0, minCount = -1, maxCount = 0;
	for (int i = 0; i < sThreads; i++) {
		pthread_join(threads[i], NULL);
		total += sCount[i];
		if (minCount < 0 || sCount[i] < minCount)
			minCount = sCount[i];
		if (sCount[i] > maxCount)
			maxCount = sCount[i];
	}
	double elapsed = (system_time() - start) / 1e6;
	printf("%-6s thr %2d in %4ld out %4ld: %10.0f ops/s  (per-thread min %ld "
		"max %ld)\n", sMode, sThreads, sWorkIn, sWorkOut, total / elapsed,
		minCount, maxCount);
	return 0;
}
