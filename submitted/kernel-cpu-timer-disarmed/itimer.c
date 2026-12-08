/* itimer.c: getitimer() on a fresh process, then write the same value back with setitimer() in a loop, as stress-ng's
   syscall stressor does. With every timer disarmed this must never raise SIGALRM/SIGVTALRM/SIGPROF. */
#include <stdio.h>
#include <signal.h>
#include <sys/time.h>
static void show(const char *n, int w)
{
	struct itimerval v;
	if (getitimer(w, &v) < 0) { perror(n); return; }
	printf("%-8s value %ld.%06ld interval %ld.%06ld\n", n, (long)v.it_value.tv_sec, (long)v.it_value.tv_usec,
		(long)v.it_interval.tv_sec, (long)v.it_interval.tv_usec);
}
int main(void)
{
	setvbuf(stdout, NULL, _IONBF, 0);
	int w[3] = { ITIMER_REAL, ITIMER_VIRTUAL, ITIMER_PROF };
	show("REAL", ITIMER_REAL); show("VIRTUAL", ITIMER_VIRTUAL); show("PROF", ITIMER_PROF);
	for (long i = 0; i < 3000000; i++) {
		struct itimerval v, o;
		getitimer(w[i % 3], &v);
		setitimer(w[i % 3], &v, &o);
		if (i == 10) { show("REAL", ITIMER_REAL); show("VIRTUAL", ITIMER_VIRTUAL); show("PROF", ITIMER_PROF); }
	}
	printf("3000000 get/set rounds, no signal\n");
	return 0;
}
