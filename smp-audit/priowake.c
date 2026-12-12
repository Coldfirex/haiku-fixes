/*
 * priowake: wake-up latency of a priority-10 thread while priority-1 threads
 * spin on every CPU. A waker (priority 20) snoozes, notes the time and
 * releases a semaphore; the sleeper (priority 10) notes when it runs.
 * Prints the latency distribution, the indices of slow wake-ups (> 500 us)
 * and the gaps between them, to test whether slow ones are periodic.
 * Usage: priowake [wakeups] [spinners (default: CPU count)] [gap us]
 *	[sleeper priority (10)] [spinner priority (1)]
 */
#include <OS.h>
#include <stdio.h>
#include <stdlib.h>

static sem_id sSem;
static volatile bigtime_t sReleased;
static volatile int sStop;
static int sSpinPrio = 1, sSleepPrio = 10;
static bigtime_t* sLat;
static int sCount;

static status_t
spinner(void* arg)
{
	while (!sStop)
		;
	return 0;
}

static status_t
sleeper(void* arg)
{
	for (int i = 0; i < sCount; i++) {
		acquire_sem(sSem);
		sLat[i] = system_time() - sReleased;
	}
	return 0;
}

int
main(int argc, char** argv)
{
	system_info info;
	get_system_info(&info);
	sCount = argc > 1 ? atoi(argv[1]) : 2000;
	int spinners = argc > 2 ? atoi(argv[2]) : (int)info.cpu_count;
	bigtime_t gap = argc > 3 ? atoll(argv[3]) : 2000;
	if (argc > 4) sSleepPrio = atoi(argv[4]);
	if (argc > 5) sSpinPrio = atoi(argv[5]);
	sLat = calloc(sCount, sizeof(bigtime_t));
	sSem = create_sem(0, "priowake");

	thread_id spin[64];
	for (int i = 0; i < spinners && i < 64; i++) {
		spin[i] = spawn_thread(spinner, "spinner", sSpinPrio, NULL);
		resume_thread(spin[i]);
	}
	thread_id s = spawn_thread(sleeper, "sleeper", sSleepPrio, NULL);
	resume_thread(s);
	set_thread_priority(find_thread(NULL), 20);
	snooze(100000);

	for (int i = 0; i < sCount; i++) {
		snooze(gap);
		sReleased = system_time();
		release_sem(sSem);
	}
	status_t r;
	wait_for_thread(s, &r);
	sStop = 1;
	for (int i = 0; i < spinners && i < 64; i++)
		wait_for_thread(spin[i], &r);

	long buckets[5] = {0};	/* <50, <200, <500, <2000, >=2000 us */
	bigtime_t sum = 0, worst = 0;
	for (int i = 0; i < sCount; i++) {
		bigtime_t l = sLat[i];
		sum += l; if (l > worst) worst = l;
		buckets[l < 50 ? 0 : l < 200 ? 1 : l < 500 ? 2 : l < 2000 ? 3 : 4]++;
	}
	printf("%d wakeups (prio %d), %d spinners (prio %d), gap %lld us: mean %lld us, worst %lld us\n",
		sCount, sSleepPrio, spinners, sSpinPrio, (long long)gap, (long long)(sum / sCount),
		(long long)worst);
	printf("  <50 us %ld, <200 %ld, <500 %ld, <2000 %ld, >=2000 %ld\n",
		buckets[0], buckets[1], buckets[2], buckets[3], buckets[4]);
	printf("  slow (>500 us) gaps:");
	int last = -1, shown = 0;
	long gapHist[21] = {0};
	for (int i = 0; i < sCount; i++) {
		if (sLat[i] <= 500)
			continue;
		if (last >= 0) {
			int g = i - last;
			gapHist[g > 20 ? 20 : g]++;
			if (shown++ < 40)
				printf(" %d", g);
		}
		last = i;
	}
	printf("\n  gap histogram:");
	for (int g = 1; g <= 20; g++)
		if (gapHist[g])
			printf(" %d%s:%ld", g, g == 20 ? "+" : "", gapHist[g]);
	printf("\nRESULT: done\n");
	return 0;
}
