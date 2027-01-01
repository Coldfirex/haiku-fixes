/* faultn THREADS MB SECONDS: threads of one team, each touches its own area again and again (new area each pass); prints faults/s */
#include <OS.h>
#include <pthread.h>
#include <stdio.h>
#include <stdlib.h>
static size_t sSize; static bigtime_t sEnd; static long long sN[64];
static void* w(void* a) { long i = (long)a; while (system_time() < sEnd) { void* p; area_id x = create_area("f", &p, B_ANY_ADDRESS, sSize, B_NO_LOCK, B_READ_AREA | B_WRITE_AREA);
	if (x < 0) { printf("create_area failed\n"); return NULL; } for (size_t k = 0; k < sSize; k += B_PAGE_SIZE) { ((volatile char*)p)[k] = 1; if ((k & 0xfffff) == 0 && system_time() >= sEnd) break; sN[i] += 1; } delete_area(x); } return NULL; }
int main(int c, char** v) { int n = atoi(v[1]); pthread_t t[64]; long long s = 0; int sec = atoi(v[3]); sSize = (size_t)atoi(v[2]) << 20; sEnd = system_time() + sec * 1000000LL;
	for (long i = 0; i < n; i++) pthread_create(&t[i], NULL, w, (void*)i);
	for (int i = 0; i < n; i++) { pthread_join(t[i], NULL); s += sN[i]; }
	printf("faultn %d threads: %lld faults/s\n", n, s / sec); return 0; }
