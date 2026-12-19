/* hogs2 <MiB to leave free> <seconds>: hogs.c with the per-process cap NCAP x 4 MiB (default 400), for machines with more memory */
#include <OS.h>
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/wait.h>
#include <time.h>
#include <unistd.h>
#ifndef NCAP
#define NCAP 400
#endif
static long freeMiB(void) { system_info i; get_system_info(&i); return (long)((i.max_pages - i.used_pages) / 256); }
int main(int c, char** v)
{
	long leave = atol(v[1]), low = 1 << 30, all; time_t end = time(NULL) + atoi(v[2]); pid_t p[4]; int i;
	all = freeMiB(); printf("free at the start: %ld MiB\n", all); fflush(stdout);
	for (i = 0; i < 4; i++) if ((p[i] = fork()) == 0) {
		char* m[NCAP]; int n = 0, k; size_t o;
		while (time(NULL) < end) {
			if (freeMiB() > leave && n < NCAP) { m[n] = malloc(4 << 20); if (m[n] == NULL) { usleep(100000); continue; } memset(m[n++], 1, 4 << 20); }
			else { for (k = 0; k < n; k++) for (o = 0; o < 4 << 20; o += 4096) m[k][o]++; if (freeMiB() < leave / 2 && n > 0) free(m[--n]); usleep(200000); } }
		_exit(0); }
	while (time(NULL) < end) { long f = freeMiB(); if (f < low) low = f; usleep(200000); }
	for (i = 0; i < 4; i++) { kill(p[i], SIGKILL); waitpid(p[i], NULL, 0); }
	printf("lowest free: %ld MiB\n", low); return 0;
}
