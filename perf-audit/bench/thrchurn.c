/* thrchurn: N threads each create+join a thread in a loop; report pthread_create errors by code. */
#include <OS.h>
#include <pthread.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
static volatile int sStop; static long sOk[64], sErr[64]; static int sCode[64];
static void* nop(void* a) { return NULL; }
static void* w(void* a) { int id = (int)(long)a; while (!sStop) { pthread_t t; int r = pthread_create(&t, NULL, nop, NULL); if (r) { if (!sErr[id]++) sCode[id] = r; snooze(100); continue; } pthread_join(t, NULL); sOk[id]++; } return NULL; }
int main(int c, char** v) { int n = c > 1 ? atoi(v[1]) : 8, s = c > 2 ? atoi(v[2]) : 10; pthread_t t[64];
for (int i = 0; i < n; i++) pthread_create(&t[i], NULL, w, (void*)(long)i);
for (int k = 0; k < s; k++) { snooze(1000000); system_info si; get_system_info(&si); printf("t=%d used_threads=%u max=%u\n", k + 1, si.used_threads, si.max_threads); }
sStop = 1; long ok = 0, err = 0; for (int i = 0; i < n; i++) { pthread_join(t[i], NULL); ok += sOk[i]; err += sErr[i]; if (sErr[i]) printf("worker %d: %ld errors, first %d (%s)\n", i, sErr[i], sCode[i], strerror(sCode[i])); }
printf("thrchurn %d workers %d s: %ld created, %ld failed\n", n, s, ok, err); return 0; }
