/* mallocscal [maxthreads] [ops] [mode]: N threads each do ops malloc/free on
   a 64-slot working set. mode s: 16-256 B, m: 4-64 KiB, l: 128 KiB-1 MiB,
   x: 90% small + 10% 16-128 KiB. Each block is touched. Prints seconds. */
#include <OS.h>
#include <pthread.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
static long sM; static char sMode = 's';
static size_t pick(unsigned r) {
	switch (sMode) {
	case 'm': return 4096 + (r % 61440);
	case 'l': return 131072 + (r % 917504);
	case 'x': return (r % 10) ? 16 + (r % 241) : 16384 + (r % 114688);
	default: return 16 + (r % 241);
	}
}
static void* w(void* a) { void* s[64] = { 0 }; unsigned r = (unsigned)(long)a * 2654435761u + 1;
	for (long i = 0; i < sM; i++) { r = r * 1103515245 + 12345; int k = (r >> 8) & 63; free(s[k]);
		size_t n = pick(r >> 12); s[k] = malloc(n); if (s[k]) ((char*)s[k])[n - 1] = ((char*)s[k])[0] = 1; }
	for (int k = 0; k < 64; k++) free(s[k]); return NULL; }
int main(int c, char** v) { sM = c > 2 ? atol(v[2]) : 2000000; if (c > 3) sMode = v[3][0]; int ns[] = { 1, 2, 4, 8 };
double t1 = 0;
for (int j = 0; j < 4; j++) { int n = ns[j]; if (c > 1 && n > atoi(v[1])) break; pthread_t t[8]; bigtime_t s = system_time();
	for (int i = 0; i < n; i++) pthread_create(&t[i], NULL, w, (void*)(long)(i + 1));
	for (int i = 0; i < n; i++) pthread_join(t[i], NULL);
	double sec = (system_time() - s) / 1e6; if (n == 1) t1 = sec;
	printf("mallocscal %c %d threads x %ld: %.2f s (%.1fx the 1-thread time)\n", sMode, n, sM, sec, sec / t1); fflush(stdout); }
return 0; }
