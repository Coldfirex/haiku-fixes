/* pingpong: two processes bounce one byte over two pipes for <s> seconds;
 * prints round trips/s and the worst round trip. */
#include <stdio.h>
#include <stdlib.h>
#include <unistd.h>
#include <sys/time.h>
static double now(void) { struct timeval t; gettimeofday(&t, 0); return t.tv_sec + t.tv_usec / 1e6; }
int main(int argc, char **argv)
{
	double secs = argc > 1 ? atof(argv[1]) : 3;
	int a[2], b[2]; char c = 0; pipe(a); pipe(b);
	if (fork() == 0) { close(a[1]); close(b[0]); while (read(a[0], &c, 1) == 1) write(b[1], &c, 1); _exit(0); }
	long n = 0; double start = now(), worst = 0;
	while (now() - start < secs) {
		double t = now(); write(a[1], &c, 1); read(b[0], &c, 1);
		t = now() - t; if (t > worst) worst = t; n++;
	}
	close(a[1]);
	printf("pingpong: %.0f round trips/s, worst %.2f ms\n", n / (now() - start), worst * 1e3);
	return 0;
}
