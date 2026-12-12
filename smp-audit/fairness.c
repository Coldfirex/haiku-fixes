/*
 * fairness: CPU time shares of higher-priority threads that run most of the
 * time but sleep briefly, and of lower-priority hogs, on all CPUs.
 * B "bursty" threads (priority 10): spin BURST us, snooze SLEEP us, repeat.
 * H hog threads (priority 5): spin.
 * Prints each group's CPU time (user + kernel, from get_thread_info) as a
 * percentage of seconds x CPU count.
 * Usage: fairness [bursty] [hogs] [burst us] [sleep us] [seconds]
 */
#include <OS.h>
#include <stdio.h>
#include <stdlib.h>

static volatile int sStop;
static bigtime_t sBurst, sSleep;

static status_t
hog(void* arg)
{
	while (!sStop)
		;
	return 0;
}

static status_t
bursty(void* arg)
{
	while (!sStop) {
		bigtime_t end = system_time() + sBurst;
		while (system_time() < end && !sStop)
			;
		snooze(sSleep);
	}
	return 0;
}

static bigtime_t
cpu_time(thread_id t)
{
	thread_info info;
	if (get_thread_info(t, &info) != B_OK)
		return 0;
	return info.user_time + info.kernel_time;
}

int
main(int argc, char** argv)
{
	system_info info;
	get_system_info(&info);
	int cpus = info.cpu_count;
	int bursties = argc > 1 ? atoi(argv[1]) : cpus;
	int hogs = argc > 2 ? atoi(argv[2]) : cpus;
	sBurst = argc > 3 ? atoll(argv[3]) : 900;
	sSleep = argc > 4 ? atoll(argv[4]) : 100;
	int seconds = argc > 5 ? atoi(argv[5]) : 5;
	set_thread_priority(find_thread(NULL), 20);

	thread_id b[64], h[64];
	for (int i = 0; i < bursties && i < 64; i++) {
		b[i] = spawn_thread(bursty, "bursty", 10, NULL);
		resume_thread(b[i]);
	}
	for (int i = 0; i < hogs && i < 64; i++) {
		h[i] = spawn_thread(hog, "hog", 5, NULL);
		resume_thread(h[i]);
	}
	bigtime_t start = system_time();
	snooze(seconds * 1000000LL);
	bigtime_t bt = 0, ht = 0;
	for (int i = 0; i < bursties && i < 64; i++)
		bt += cpu_time(b[i]);
	for (int i = 0; i < hogs && i < 64; i++)
		ht += cpu_time(h[i]);
	double total = (double)(system_time() - start) * cpus;
	sStop = 1;
	status_t r;
	for (int i = 0; i < bursties && i < 64; i++)
		wait_for_thread(b[i], &r);
	for (int i = 0; i < hogs && i < 64; i++)
		wait_for_thread(h[i], &r);

	double want = 100.0 * bursties * sBurst / (sBurst + sSleep) / cpus;
	printf("%d bursty (prio 10, %lld/%lld us), %d hogs (prio 5), %d CPUs, "
		"%d s: bursty %.1f%% of all CPU time (wants %.1f%%), hogs %.1f%%\n",
		bursties, (long long)sBurst, (long long)sSleep, hogs, cpus, seconds,
		100.0 * bt / total, want, 100.0 * ht / total);
	printf("RESULT: done\n");
	return 0;
}
