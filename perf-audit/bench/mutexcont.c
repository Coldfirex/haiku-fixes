/* mutexcont [ops]: N threads (1,2,4,8) share one pthread mutex, each does ops
   lock/increment/unlock. Also 2 threads sharing a mutex while others idle. */
#include <OS.h>
#include <pthread.h>
#include <stdio.h>
#include <stdlib.h>
static pthread_mutex_t sM = PTHREAD_MUTEX_INITIALIZER; static long sOps; static volatile long sCount;
static void* w(void* a) { for (long i = 0; i < sOps; i++) { pthread_mutex_lock(&sM); sCount++; pthread_mutex_unlock(&sM); } return NULL; }
int main(int c, char** v) { sOps = c > 1 ? atol(v[1]) : 1000000; double t1 = 0;
for (int n = 1; n <= 8; n *= 2) { pthread_t t[8]; bigtime_t s = system_time();
	for (int i = 0; i < n; i++) pthread_create(&t[i], NULL, w, NULL);
	for (int i = 0; i < n; i++) pthread_join(t[i], NULL);
	double sec = (system_time() - s) / 1e6; if (n == 1) t1 = sec;
	printf("mutexcont %d threads x %ld: %.3f s, %.0f lock/unlock per s total (%.1fx the 1-thread time)\n", n, sOps, sec, n * sOps / sec, sec / t1); }
return 0; }
