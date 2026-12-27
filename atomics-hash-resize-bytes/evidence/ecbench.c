/* ecbench DIR NAMES: cost of a new name in the entry cache as the cache fills, then a check with several threads */
#include <OS.h>
#include <errno.h>
#include <fcntl.h>
#include <pthread.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <unistd.h>
static int gBad; static volatile int gStop; static const char* gDir;
static bigtime_t cpu(void) { thread_info t; get_thread_info(find_thread(NULL), &t); return t.kernel_time + t.user_time; }
static void* worker(void* arg)
{
	long id = (long)arg, n = 0; char p[512], q[512]; struct stat st; int fd;
	while (!gStop) {
		long k = n % 500;
		snprintf(p, sizeof(p), "%s/t%ld-%ld", gDir, id, k); snprintf(q, sizeof(q), "%s/r%ld-%ld", gDir, id, k);
		if (stat(p, &st) == 0) { printf("BAD %s is there before it was created\n", p); atomic_add((int32*)&gBad, 1); }
		fd = open(p, O_CREAT | O_EXCL | O_RDWR, 0644); if (fd < 0) { printf("BAD create %s: %s\n", p, strerror(errno)); atomic_add((int32*)&gBad, 1); } else close(fd);
		if (stat(p, &st) != 0) { printf("BAD %s missing after create\n", p); atomic_add((int32*)&gBad, 1); }
		if (rename(p, q) != 0 || stat(q, &st) != 0 || stat(p, &st) == 0) { printf("BAD rename %s\n", p); atomic_add((int32*)&gBad, 1); }
		if (unlink(q) != 0 || stat(q, &st) == 0) { printf("BAD unlink %s\n", q); atomic_add((int32*)&gBad, 1); }
		snprintf(p, sizeof(p), "%s/none%ld-%ld", gDir, id, n); if (stat(p, &st) == 0) { printf("BAD %s exists\n", p); atomic_add((int32*)&gBad, 1); }
		n++;
	}
	return (void*)n;
}
int main(int argc, char** argv)
{
	char p[512]; struct stat st; long i, j, names = atol(argv[2]), total = 0; bigtime_t a, c, all; pthread_t t[4]; void* r;
	gDir = argv[1]; mkdir(gDir, 0755); all = system_time();
	for (i = 0; i < names; ) {
		long left = names < 10000 ? names : 10000; a = system_time(); c = cpu();
		for (j = 0; j < left; j++, i++) { snprintf(p, sizeof(p), "%s/missing%ld", gDir, i); stat(p, &st); if (system_time() - a > 60000000) { j++; i++; break; } }
		printf("EC new names up to %6ld: %7.2f us each, cpu %7.2f us\n", i, (double)(system_time() - a) / j, (double)(cpu() - c) / j); fflush(stdout);
		if (system_time() - all > 300000000) { printf("EC stopped after 300 s\n"); break; }
	}
	a = system_time(); for (i = 0; i < 500; i++) { snprintf(p, sizeof(p), "%s/c%ld", gDir, i); close(open(p, O_CREAT | O_RDWR, 0644)); }
	printf("EC create 500 files: %.2f us each\n", (double)(system_time() - a) / 500);
	a = system_time(); for (i = 0; i < 100; i++) system("/bin/true"); printf("EC sh -c /bin/true: %.2f us each\n", (double)(system_time() - a) / 100); fflush(stdout);
	for (i = 0; i < 500; i++) { snprintf(p, sizeof(p), "%s/c%ld", gDir, i); if (stat(p, &st) != 0) { gBad++; printf("BAD %s missing\n", p); } }
	a = system_time(); for (j = 0; j < 200; j++) for (i = 0; i < 500; i++) { snprintf(p, sizeof(p), "%s/c%ld", gDir, i); stat(p, &st); }
	printf("EC stat of cached names: %.3f us each\n", (double)(system_time() - a) / 100000);
	a = system_time(); for (i = 0; i < 500; i++) { snprintf(p, sizeof(p), "%s/c%ld", gDir, i); unlink(p); }
	printf("EC delete 500 files: %.2f us each\n", (double)(system_time() - a) / 500); fflush(stdout);
	for (i = 0; i < 4; i++) pthread_create(&t[i], NULL, worker, (void*)i);
	sleep(60); gStop = 1; for (i = 0; i < 4; i++) { pthread_join(t[i], &r); total += (long)r; }
	printf("EC 4 threads, 60 s: %ld rounds, bad %d\n", total, gBad); rmdir(gDir);
	return gBad != 0;
}
