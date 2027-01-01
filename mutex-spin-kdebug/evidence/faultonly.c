/* faultonly [maxthreads] [MB]: each thread creates its own area of MB MiB
   (untimed), then the timed part touches every page once (one soft fault per
   page). Threads of one team; "-p" as 3rd arg uses processes instead. */
#include <OS.h>
#include <pthread.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/wait.h>
#include <unistd.h>
static size_t sSize; static volatile int sGo;
static void* w(void* a) { char* p = a; while (!sGo) ; for (size_t i = 0; i < sSize; i += B_PAGE_SIZE) p[i] = 1; return NULL; }
int main(int c, char** v) { int max = c > 1 ? atoi(v[1]) : 8; sSize = (size_t)(c > 2 ? atoi(v[2]) : 128) << 20; int procs = c > 3 && !strcmp(v[3], "-p");
for (int n = 1; n <= max; n *= 2) { void* a[8]; area_id id[8]; pthread_t t[8];
	if (procs) { int fds[2]; pipe(fds); bigtime_t s = 0; pid_t pid[8];
		for (int i = 0; i < n; i++) if (!(pid[i] = fork())) { char b; void* q; area_id x = create_area("f", &q, B_ANY_ADDRESS, sSize, B_NO_LOCK, B_READ_AREA | B_WRITE_AREA);
			if (x < 0) _exit(1); read(fds[0], &b, 1); for (size_t k = 0; k < sSize; k += B_PAGE_SIZE) ((char*)q)[k] = 1; _exit(0); }
		snooze(300000); s = system_time(); write(fds[1], "xxxxxxxx", n);
		for (int i = 0; i < n; i++) waitpid(pid[i], NULL, 0);
		double sec = (system_time() - s) / 1e6; printf("faultonly procs   %d x %zu MiB: %.3f s, %.0f faults/s total\n", n, sSize >> 20, sec, n * (sSize / B_PAGE_SIZE) / sec);
		close(fds[0]); close(fds[1]); continue; }
	for (int i = 0; i < n; i++) { id[i] = create_area("f", &a[i], B_ANY_ADDRESS, sSize, B_NO_LOCK, B_READ_AREA | B_WRITE_AREA); if (id[i] < 0) { printf("create_area failed\n"); return 1; } }
	sGo = 0; for (int i = 0; i < n; i++) pthread_create(&t[i], NULL, w, a[i]);
	snooze(100000); bigtime_t s = system_time(); sGo = 1;
	for (int i = 0; i < n; i++) pthread_join(t[i], NULL);
	double sec = (system_time() - s) / 1e6; printf("faultonly threads %d x %zu MiB: %.3f s, %.0f faults/s total\n", n, sSize >> 20, sec, n * (sSize / B_PAGE_SIZE) / sec);
	for (int i = 0; i < n; i++) delete_area(id[i]); }
return 0; }
