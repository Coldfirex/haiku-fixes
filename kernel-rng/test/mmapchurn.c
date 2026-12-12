/*
 * mmapchurn: T threads each map and unmap anonymous areas at randomized
 * addresses N times (secure_get_random() under the address space lock),
 * then prints the time per pair.
 * Usage: mmapchurn [threads] [iterations]
 */
#include <OS.h>
#include <pthread.h>
#include <stdio.h>
#include <stdlib.h>
#include <sys/mman.h>

static int sIterations;

static void*
churn(void* arg)
{
	for (int i = 0; i < sIterations; i++) {
		void* p = mmap(NULL, 65536, PROT_READ | PROT_WRITE,
			MAP_PRIVATE | MAP_ANONYMOUS, -1, 0);
		if (p == MAP_FAILED) {
			perror("mmap");
			exit(1);
		}
		((char*)p)[0] = 1;
		munmap(p, 65536);
	}
	return NULL;
}

int
main(int argc, char** argv)
{
	int threads = argc > 1 ? atoi(argv[1]) : 8;
	sIterations = argc > 2 ? atoi(argv[2]) : 100000;
	pthread_t t[64];
	bigtime_t start = system_time();
	for (int i = 0; i < threads && i < 64; i++)
		pthread_create(&t[i], NULL, churn, NULL);
	for (int i = 0; i < threads && i < 64; i++)
		pthread_join(t[i], NULL);
	bigtime_t elapsed = system_time() - start;
	printf("mmapchurn: %d threads x %d map+unmap in %.3f s, %.2f us per pair "
		"per thread\n", threads, sIterations, elapsed / 1e6,
		(double)elapsed / sIterations);
	return 0;
}
