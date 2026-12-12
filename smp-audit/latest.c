/*
 * latest: call estimate_max_scheduling_latency() on a thread that has never
 * run (no scheduler core yet), which takes the random-core branch in
 * _user_estimate_max_scheduling_latency(). Prints a histogram of the values.
 * Usage: latest [calls]
 */
#include <OS.h>
#include <scheduler.h>
#include <stdio.h>
#include <stdlib.h>

static status_t idle_thread(void* arg) { return 0; }

int
main(int argc, char** argv)
{
	long calls = argc > 1 ? atol(argv[1]) : 1000000;
	thread_id t = spawn_thread(idle_thread, "never run", B_NORMAL_PRIORITY,
		NULL);
	if (t < 0) { perror("spawn_thread"); return 1; }

	bigtime_t vals[64]; long counts[64]; int n = 0;
	for (long i = 0; i < calls; i++) {
		bigtime_t v = estimate_max_scheduling_latency(t);
		int j;
		for (j = 0; j < n && vals[j] != v; j++)
			;
		if (j == n && n < 64) { vals[n] = v; counts[n] = 0; n++; }
		if (j < 64) counts[j]++;
	}
	printf("never-run thread, %ld calls:\n", calls);
	for (int j = 0; j < n; j++)
		printf("  %lld us: %ld\n", (long long)vals[j], counts[j]);
	printf("own thread: %lld us\n",
		(long long)estimate_max_scheduling_latency(find_thread(NULL)));
	kill_thread(t);
	printf("RESULT: done\n");
	return 0;
}
