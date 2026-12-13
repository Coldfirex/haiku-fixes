/* forklat: per fork, time until the child runs (pipe byte), and from the
 * child's _exit() to waitpid() returning; optional exec of /bin/true.
 * usage: forklat <count> [exec]  -> averages and maxima in us */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include <sys/wait.h>
#include <sys/time.h>
static double now(void) { struct timeval t; gettimeofday(&t, 0); return t.tv_sec * 1e6 + t.tv_usec; }
int main(int argc, char **argv)
{
	int n = argc > 1 ? atoi(argv[1]) : 200, ex = argc > 2;
	double s1 = 0, s2 = 0, m1 = 0, m2 = 0, s3 = 0, m3 = 0;
	for (int i = 0; i < n; i++) {
		int p[2]; pipe(p); double t0 = now(), tc;
		pid_t c = fork();
		if (c == 0) {
			double t = now(); write(p[1], &t, sizeof t);
			if (ex) execl("/bin/true", "true", (char*)0);
			t = now(); write(p[1], &t, sizeof t); _exit(0);
		}
		close(p[1]); read(p[0], &tc, sizeof tc);
		double te = 0;
		int got = read(p[0], &te, sizeof te);
		double t3 = now();
		waitpid(c, NULL, 0);
		double t4 = now();
		double d1 = tc - t0, d2 = t4 - (got == sizeof te ? te : t3), d3 = t4 - t0;
		s1 += d1; s2 += d2; s3 += d3;
		if (d1 > m1) m1 = d1; if (d2 > m2) m2 = d2; if (d3 > m3) m3 = d3;
		close(p[0]);
	}
	printf("%s n=%d: fork->child runs avg %.0f max %.0f us; %s->reaped avg %.0f max %.0f us; total avg %.0f max %.0f us\n",
		ex ? "fork+exec" : "fork", n, s1 / n, m1, ex ? "exec done(pipe EOF)" : "child exit", s2 / n, m2, s3 / n, m3);
	return 0;
}
