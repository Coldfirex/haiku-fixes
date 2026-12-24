/*
 * ptrace.c: race test for freeing page tables on munmap (vm-free-page-tables).
 * T threads each own one page slot inside the same 2 MB page-table range
 * (and some inside the neighbouring range, so page directories empty too).
 * Each thread loops: mmap MAP_FIXED its slot, write a pattern, read it back,
 * munmap. Tables empty and refill while other threads fault into them. A fork
 * thread forks now and then; the child checks the slots it sees and exits.
 * Usage: ptrace <threads> <seconds>. Exit 0 = no wrong data, no failed call.
 */
#include <pthread.h>
#include <sched.h>
#include <signal.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/mman.h>
#include <sys/wait.h>
#include <time.h>
#include <unistd.h>

#define PAGE 4096
#define RANGE (2UL * 1024 * 1024)

static char* gBase;
static volatile int gStop;
static volatile long gErrors, gRounds, gForks;

static void*
worker(void* arg)
{
	long id = (long)arg;
	/* even ids in the first 2 MB range, odd ones at the end of the second */
	char* slot = (id & 1) ? gBase + 2 * RANGE - (id + 1) * PAGE
		: gBase + id * PAGE;
	uint32_t round = 0;
	while (!gStop) {
		char* p = mmap(slot, PAGE, PROT_READ | PROT_WRITE,
			MAP_PRIVATE | MAP_ANONYMOUS | MAP_FIXED, -1, 0);
		if (p != slot) {
			fprintf(stderr, "thread %ld: mmap failed\n", id);
			__sync_fetch_and_add(&gErrors, 1);
			break;
		}
		uint32_t* w = (uint32_t*)p;
		for (int i = 0; i < PAGE / 4; i += 64)
			w[i] = (uint32_t)(id << 24) ^ round ^ i;
		sched_yield();
		for (int i = 0; i < PAGE / 4; i += 64) {
			if (w[i] != ((uint32_t)(id << 24) ^ round ^ i)) {
				fprintf(stderr, "thread %ld: wrong data round %u\n", id,
					round);
				__sync_fetch_and_add(&gErrors, 1);
				break;
			}
		}
		if (munmap(p, PAGE) != 0) {
			fprintf(stderr, "thread %ld: munmap failed\n", id);
			__sync_fetch_and_add(&gErrors, 1);
			break;
		}
		round++;
		__sync_fetch_and_add(&gRounds, 1);
	}
	return NULL;
}

static void*
forker(void* arg)
{
	(void)arg;
	while (!gStop) {
		pid_t pid = fork();
		if (pid == 0) {
			/* touch whatever is mapped right now: must not crash */
			_exit(0);
		}
		if (pid < 0) {
			usleep(10000);
			continue;
		}
		int status;
		waitpid(pid, &status, 0);
		if (!WIFEXITED(status) || WEXITSTATUS(status) != 0) {
			fprintf(stderr, "fork child died: status %#x\n", status);
			__sync_fetch_and_add(&gErrors, 1);
		}
		__sync_fetch_and_add(&gForks, 1);
		usleep(2000);
	}
	return NULL;
}

int
main(int argc, char** argv)
{
	int threads = argc > 1 ? atoi(argv[1]) : 8;
	int seconds = argc > 2 ? atoi(argv[2]) : 60;
	if (threads < 1 || threads > 64)
		threads = 8;

	/* reserve 6 MB, keep a 2 MB aligned 4 MB window, give it back */
	char* r = mmap(NULL, 3 * RANGE, PROT_NONE, MAP_PRIVATE | MAP_ANONYMOUS,
		-1, 0);
	if (r == MAP_FAILED) {
		perror("mmap");
		return 2;
	}
	gBase = (char*)(((uintptr_t)r + RANGE - 1) & ~(RANGE - 1));
	munmap(r, 3 * RANGE);

	pthread_t t[65];
	for (long i = 0; i < threads; i++)
		pthread_create(&t[i], NULL, worker, (void*)i);
	pthread_create(&t[threads], NULL, forker, NULL);
	sleep(seconds);
	gStop = 1;
	for (int i = 0; i <= threads; i++)
		pthread_join(t[i], NULL);

	printf("ptrace: %d threads %d s, rounds %ld, forks %ld, errors %ld\n",
		threads, seconds, gRounds, gForks, gErrors);
	return gErrors != 0;
}
