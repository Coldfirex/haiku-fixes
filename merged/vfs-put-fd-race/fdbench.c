/* fdbench: cost of get_fd()/put_fd(): fcntl(F_GETFL) on one shared descriptor, or on one per thread; ns per call, all threads together
 * gcc -O2 -o fdbench fdbench.c */
#include <fcntl.h>
#include <pthread.h>
#include <stdio.h>
#include <unistd.h>
#include <OS.h>
#define LOOPS 3000000
static int sShared;
static int sFD;
static void* run(void* arg)
{
	int i, fd = sShared ? sFD : dup(open("/boot/home", O_RDONLY));
	for (i = 0; i < LOOPS; i++)
		fcntl(fd, F_GETFL);
	if (!sShared)
		close(fd);
	return NULL;
}
int main(void)
{
	int n, i, r;
	sFD = open("/boot/home", O_RDONLY);
	for (r = 0; r < 5; r++) {
		for (sShared = 0; sShared < 2; sShared++) {
			for (n = 1; n <= 4; n *= 4) {
				pthread_t t[4];
				bigtime_t start = system_time();
				for (i = 0; i < n; i++)
					pthread_create(&t[i], NULL, run, NULL);
				for (i = 0; i < n; i++)
					pthread_join(t[i], NULL);
				printf("%s %d threads: %.1f ns\n", sShared ? "shared" : "own", n, (system_time() - start) * 1000.0 / ((double)LOOPS * n));
			}
		}
	}
	return 0;
}
