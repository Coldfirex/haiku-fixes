/*
 * hostwake.c : host-only latencies that QEMU depends on, no VM involved.
 *   cond   - pthread_cond_signal to a thread waiting in pthread_cond_wait
 *   pipe   - write() to a pipe a thread waits on in poll()
 *   signal - pthread_kill to a thread spinning in user space / sleeping
 * Each: 2000 round trips, waker and sleeper on different threads.
 */
#include <errno.h>
#include <poll.h>
#include <pthread.h>
#include <signal.h>
#include <stdio.h>
#include <string.h>
#include <time.h>
#include <stdlib.h>
#include <unistd.h>

enum { N = 2000 };

static double
now_us(void)
{
	struct timespec ts;
	clock_gettime(CLOCK_MONOTONIC, &ts);
	return ts.tv_sec * 1e6 + ts.tv_nsec / 1e3;
}

static void
report(const char *what, double *t, int n)
{
	double sum = 0, worst = 0;
	int over100 = 0;
	for (int i = 0; i < n; i++) {
		sum += t[i];
		if (t[i] > worst)
			worst = t[i];
		if (t[i] > 100)
			over100++;
	}
	printf("%-34s mean %7.1f us, worst %8.1f us, %d of %d over 100 us\n",
		what, sum / n, worst, over100, n);
}

static double t[N];
static volatile double sSent;
static volatile int sSeq, sAck;

/* cond */
static pthread_mutex_t m = PTHREAD_MUTEX_INITIALIZER;
static pthread_cond_t c = PTHREAD_COND_INITIALIZER;

static void *
cond_sleeper(void *arg)
{
	(void)arg;
	for (int i = 1; i <= N; i++) {
		pthread_mutex_lock(&m);
		while (sSeq < i)
			pthread_cond_wait(&c, &m);
		t[i - 1] = now_us() - sSent;
		sAck = i;
		pthread_mutex_unlock(&m);
	}
	return NULL;
}

/* pipe */
static int fds[2];

static void *
pipe_sleeper(void *arg)
{
	(void)arg;
	char b;
	struct pollfd p = { fds[0], POLLIN, 0 };
	for (int i = 1; i <= N; i++) {
		poll(&p, 1, -1);
		read(fds[0], &b, 1);
		t[i - 1] = now_us() - sSent;
		sAck = i;
	}
	return NULL;
}

/* signal */
static volatile int sGot;
static volatile int sStop, sSpin;

static void
on_sig(int s)
{
	(void)s;
	t[sGot] = now_us() - sSent;
	sGot++;
}

static void *
sig_target(void *arg)
{
	(void)arg;
	while (!sStop) {
		if (!sSpin)
			usleep(100000);
	}
	return NULL;
}

static void
wait_ack(int i)
{
	while (sAck < i)
		;
}

int
main(void)
{
	pthread_t th;
	int gap = 200;
	char *e = getenv("GAP");
	if (e != NULL)
		gap = atoi(e);
	printf("gap between wakeups: %d us\n", gap);

	sSeq = sAck = 0;
	pthread_create(&th, NULL, cond_sleeper, NULL);
	usleep(10000);
	for (int i = 1; i <= N; i++) {
		usleep(gap);
		pthread_mutex_lock(&m);
		sSent = now_us();
		sSeq = i;
		pthread_cond_signal(&c);
		pthread_mutex_unlock(&m);
		wait_ack(i);
	}
	pthread_join(th, NULL);
	report("pthread_cond wakeup", t, N);

	pipe(fds);
	sAck = 0;
	pthread_create(&th, NULL, pipe_sleeper, NULL);
	usleep(10000);
	for (int i = 1; i <= N; i++) {
		usleep(gap);
		sSent = now_us();
		write(fds[1], "x", 1);
		wait_ack(i);
	}
	pthread_join(th, NULL);
	report("pipe + poll wakeup", t, N);

	struct sigaction sa;
	memset(&sa, 0, sizeof(sa));
	sa.sa_handler = on_sig;
	sigaction(SIGUSR1, &sa, NULL);
	for (int spin = 1; spin >= 0; spin--) {
		sSpin = spin;
		sStop = 0;
		sGot = 0;
		pthread_create(&th, NULL, sig_target, NULL);
		usleep(10000);
		int n = spin ? N : 200;
		for (int i = 0; i < n; i++) {
			usleep(spin ? 200 : 2000);
			sSent = now_us();
			pthread_kill(th, SIGUSR1);
			while (sGot <= i)
				;
		}
		sStop = 1;
		pthread_join(th, NULL);
		report(spin ? "signal to spinning thread" : "signal to sleeping thread",
			t, n);
	}
	return 0;
}
