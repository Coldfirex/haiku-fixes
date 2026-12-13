/* pagechurn: N processes (or threads), each loop: mmap anon SIZE, touch every
 * page, munmap. Reports pages/s total. Processes avoid the per-team fault
 * locks (F19), so what is left is the global page allocate/free path.
 * usage: pagechurn nworkers seconds [mib] [t]
 */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include <pthread.h>
#include <sys/mman.h>
#include <sys/wait.h>
#include <sys/time.h>

static int sSeconds = 5;
static size_t sSize = 16 << 20;

static double
now(void)
{
	struct timeval tv;
	gettimeofday(&tv, NULL);
	return tv.tv_sec + tv.tv_usec / 1e6;
}

static long
churn(void)
{
	long pages = 0;
	long pageSize = sysconf(_SC_PAGESIZE);
	double end = now() + sSeconds;
	while (now() < end) {
		char* p = mmap(NULL, sSize, PROT_READ | PROT_WRITE,
			MAP_PRIVATE | MAP_ANONYMOUS, -1, 0);
		size_t off;
		if (p == MAP_FAILED) {
			perror("mmap");
			exit(1);
		}
		for (off = 0; off < sSize; off += pageSize)
			p[off] = 1;
		munmap(p, sSize);
		pages += sSize / pageSize;
	}
	return pages;
}

static void*
thread_main(void* arg)
{
	*(long*)arg = churn();
	return NULL;
}

int
main(int argc, char** argv)
{
	int n = argc > 1 ? atoi(argv[1]) : 1;
	int useThreads = argc > 4 && argv[4][0] == 't';
	long total = 0;
	int i;
	if (argc > 2)
		sSeconds = atoi(argv[2]);
	if (argc > 3)
		sSize = (size_t)atoi(argv[3]) << 20;

	if (useThreads) {
		pthread_t t[64];
		long r[64];
		for (i = 0; i < n; i++)
			pthread_create(&t[i], NULL, thread_main, &r[i]);
		for (i = 0; i < n; i++) {
			pthread_join(t[i], NULL);
			total += r[i];
		}
	} else {
		int fds[64][2];
		for (i = 0; i < n; i++) {
			pipe(fds[i]);
			if (fork() == 0) {
				long r = churn();
				write(fds[i][1], &r, sizeof(r));
				_exit(0);
			}
		}
		for (i = 0; i < n; i++) {
			long r = 0;
			read(fds[i][0], &r, sizeof(r));
			total += r;
			wait(NULL);
		}
	}
	printf("pagechurn %s %d x %d MiB: %.0f pages/s total, %.0f per worker\n",
		useThreads ? "threads" : "procs", n, (int)(sSize >> 20),
		(double)total / sSeconds, (double)total / sSeconds / n);
	return 0;
}
