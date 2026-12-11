/*
 * hosttimer.c : how late the host wakes up from short sleeps, per call
 * (QEMU's main loop sleeps in poll()/ppoll(); a guest timer can't fire
 * earlier than that).
 */
#include <poll.h>
#include <signal.h>
#include <stdio.h>
#include <time.h>

static double
now_us(void)
{
	struct timespec ts;
	clock_gettime(CLOCK_MONOTONIC, &ts);
	return ts.tv_sec * 1e6 + ts.tv_nsec / 1e3;
}

static void
report(const char *what, double want_us, double *t, int n)
{
	double sum = 0, worst = 0;
	for (int i = 0; i < n; i++) {
		sum += t[i];
		if (t[i] > worst)
			worst = t[i];
	}
	printf("%-28s asked %6.0f us: mean %8.1f us, worst %8.1f us\n", what,
		want_us, sum / n, worst);
}

int
main(void)
{
	enum { N = 200 };
	double t[N];
	struct timespec ts;

	for (int i = 0; i < N; i++) {
		double s = now_us();
		poll(NULL, 0, 1);
		t[i] = now_us() - s;
	}
	report("poll(1 ms)", 1000, t, N);

#ifdef __HAIKU__
	for (int i = 0; i < N; i++) {
		ts.tv_sec = 0; ts.tv_nsec = 1000000;
		double s = now_us();
		ppoll(NULL, 0, &ts, NULL);
		t[i] = now_us() - s;
	}
	report("ppoll(1 ms)", 1000, t, N);
	for (int i = 0; i < N; i++) {
		ts.tv_sec = 0; ts.tv_nsec = 100000;
		double s = now_us();
		ppoll(NULL, 0, &ts, NULL);
		t[i] = now_us() - s;
	}
	report("ppoll(100 us)", 100, t, N);
#endif
	for (int i = 0; i < N; i++) {
		ts.tv_sec = 0; ts.tv_nsec = 1000000;
		double s = now_us();
		nanosleep(&ts, NULL);
		t[i] = now_us() - s;
	}
	report("nanosleep(1 ms)", 1000, t, N);
	for (int i = 0; i < N; i++) {
		ts.tv_sec = 0; ts.tv_nsec = 100000;
		double s = now_us();
		nanosleep(&ts, NULL);
		t[i] = now_us() - s;
	}
	report("nanosleep(100 us)", 100, t, N);
	return 0;
}
