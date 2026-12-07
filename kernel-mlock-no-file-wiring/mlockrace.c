/* mlockrace.c: one thread calls mlock()/munlock() on pages of a MAP_SHARED file
   mapping while another shrinks and grows the file. mlock() on a file mapping
   fails with EINVAL on RenkuOS, but user_set_memory_swappable() first wires the
   range with lock_memory_etc(); a truncate in that window frees a wired page:
   ASSERT page->WiredCount() == 0 in VMCache::_FreePageRange().
   Usage: mlockrace [seconds] */
#include <pthread.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <fcntl.h>
#include <time.h>
#include <unistd.h>
#include <errno.h>
#include <sys/mman.h>
#define NPAGES 64
static long ps; static int fd; static char *p; static volatile int stop;
static unsigned long locks, einval, truncs;
static void *locker(void *a)
{
	(void)a;
	while (!stop)
		for (int i = 0; i < NPAGES && !stop; i++) {
			if (mlock(p + i * ps, ps) == 0) { locks++; munlock(p + i * ps, ps); }
			else if (errno == EINVAL) einval++;
		}
	return NULL;
}
static void *truncer(void *a)
{
	(void)a;
	while (!stop) {
		ftruncate(fd, (rand() % NPAGES) * ps);
		ftruncate(fd, NPAGES * ps);
		truncs++;
	}
	return NULL;
}
int main(int argc, char **argv)
{
	int secs = argc > 1 ? atoi(argv[1]) : 60;
	ps = sysconf(_SC_PAGESIZE);
	fd = open("mlockrace.tmp", O_CREAT | O_RDWR | O_TRUNC, 0600); unlink("mlockrace.tmp");
	if (fd < 0 || ftruncate(fd, NPAGES * ps) < 0) { perror("file"); return 1; }
	p = mmap(NULL, NPAGES * ps, PROT_READ | PROT_WRITE, MAP_SHARED, fd, 0);
	if (p == MAP_FAILED) { perror("mmap"); return 1; }
	pthread_t t[3];
	pthread_create(&t[0], NULL, locker, NULL);
	pthread_create(&t[1], NULL, locker, NULL);
	pthread_create(&t[2], NULL, truncer, NULL);
	sleep(secs); stop = 1;
	for (int i = 0; i < 3; i++) pthread_join(t[i], NULL);
	printf("mlockrace: %d s, mlock ok %lu, EINVAL %lu, truncate rounds %lu, no crash\n", secs, locks, einval, truncs);
	return 0;
}
