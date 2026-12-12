/*
 * psmask: power saving scheduler mode, all cores busy, and threads with a CPU
 * affinity mask that keep waking up after more than the 100 ms cache expiry,
 * so that choose_core() runs for them with no idle core left.
 * Usage: psmask [seconds] [hogs (default 2 x CPUs)] [masked threads]
 * Restores the previous scheduler mode at the end.
 */
#include <OS.h>
#include <pthread.h>
#include <scheduler.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

extern status_t _kern_set_thread_affinity(thread_id id, const void* mask,
	size_t size);

static volatile int sStop;
static volatile long sWakes;

static status_t
hog(void* arg)
{
	while (!sStop)
		;
	return 0;
}

static void*
masked(void* arg)
{
	long cpu = (long)arg;
	/* syscall directly: older libroots have no pthread_setaffinity_np() */
	uint32 set[8] = { 0 };
	set[cpu / 32] = 1u << (cpu % 32);
	status_t err = _kern_set_thread_affinity(find_thread(NULL), set,
		sizeof(set));
	if (err != B_OK)
		fprintf(stderr, "_kern_set_thread_affinity: %s\n", strerror(err));
	while (!sStop) {
		snooze(150000);
		atomic_add((int32*)&sWakes, 1);
		bigtime_t end = system_time() + 2000;
		while (system_time() < end)
			;
	}
	return NULL;
}

int
main(int argc, char** argv)
{
	system_info info;
	get_system_info(&info);
	int cpus = info.cpu_count;
	int seconds = argc > 1 ? atoi(argv[1]) : 20;
	int hogs = argc > 2 ? atoi(argv[2]) : 2 * cpus;
	int nmasked = argc > 3 ? atoi(argv[3]) : cpus;

	int oldMode = get_scheduler_mode();
	status_t s = set_scheduler_mode(SCHEDULER_MODE_POWER_SAVING);
	printf("psmask: %d CPUs, %d hogs, %d masked threads, %d s; mode %d -> "
		"power saving: %s\n", cpus, hogs, nmasked, seconds, oldMode,
		s == B_OK ? "ok" : "failed");
	fflush(stdout);

	thread_id h[128];
	for (int i = 0; i < hogs && i < 128; i++) {
		h[i] = spawn_thread(hog, "hog", B_NORMAL_PRIORITY, NULL);
		resume_thread(h[i]);
	}
	snooze(1000000);	/* let load tracking see the load */

	pthread_t m[64];
	for (int i = 0; i < nmasked && i < 64; i++)
		pthread_create(&m[i], NULL, masked, (void*)(long)(i % cpus));

	for (int t = 0; t < seconds; t++) {
		snooze(1000000);
		printf("%3d s: %ld masked wake-ups\n", t + 1, sWakes);
		fflush(stdout);
	}
	sStop = 1;
	status_t r;
	for (int i = 0; i < hogs && i < 128; i++)
		wait_for_thread(h[i], &r);
	for (int i = 0; i < nmasked && i < 64; i++)
		pthread_join(m[i], NULL);
	set_scheduler_mode(oldMode);
	printf("RESULT: done, mode restored to %d\n", get_scheduler_mode());
	return 0;
}
