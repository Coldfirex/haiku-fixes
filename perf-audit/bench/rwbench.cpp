/* rwbench: N threads take and drop a read lock in a loop, with <work> ns of
 * spinning outside the lock (an app_server request between lock calls).
 * Usage: rwbench <none|atomic|rwlock|pthread> <threads> <work_ns> <secs>
 * Build: g++ -O2 -I<tree>/headers/private/shared -o rwbench rwbench.cpp */
#include <OS.h>
#include <locks.h>
#include <pthread.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

static rw_lock sLock = RW_LOCK_INITIALIZER("rwbench");
static pthread_rwlock_t sPLock = PTHREAD_RWLOCK_INITIALIZER;
static int32 sReaders;
static int sMode, sWorkLoops;
static volatile bool sStop;
static long sCount[64];

static void spin(int loops) { for (volatile int i = 0; i < loops; i++) ; }

static status_t worker(void* arg)
{
	long index = (long)arg, n = 0;
	while (!sStop) {
		switch (sMode) {
			case 1: atomic_add(&sReaders, 1); atomic_add(&sReaders, -1); break;
			case 2: rw_lock_read_lock(&sLock); rw_lock_read_unlock(&sLock); break;
			case 3: pthread_rwlock_rdlock(&sPLock); pthread_rwlock_unlock(&sPLock); break;
		}
		spin(sWorkLoops);
		n++;
	}
	sCount[index * 8 % 64] = n;
	return 0;
}

int main(int argc, char** argv)
{
	const char* modes[] = {"none", "atomic", "rwlock", "pthread"};
	for (int i = 0; i < 4; i++) if (strcmp(argv[1], modes[i]) == 0) sMode = i;
	int threads = atoi(argv[2]), work = atoi(argv[3]); double secs = atof(argv[4]);
	bigtime_t t = system_time(); spin(10000000); t = system_time() - t;
	sWorkLoops = (int)(work / 1000.0 * 10000000 / t);
	thread_id ids[8];
	for (long i = 0; i < threads; i++) {
		ids[i] = spawn_thread(worker, "w", B_NORMAL_PRIORITY, (void*)i);
		resume_thread(ids[i]);
	}
	snooze((bigtime_t)(secs * 1e6)); sStop = true;
	long total = 0;
	for (int i = 0; i < threads; i++) { status_t r; wait_for_thread(ids[i], &r); total += sCount[i * 8 % 64]; }
	printf("rwbench %-7s threads %d work %d ns: %.0f ops/s total\n", modes[sMode], threads, work, total / secs);
	return 0;
}
