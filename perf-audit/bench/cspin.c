/* cspin <seconds>: busy loop, prints how many million iterations it did
 * (a CPU share measure when several run side by side). */
#include <stdio.h>
#include <stdlib.h>
#include <time.h>
int main(int argc, char **argv)
{
	time_t end = time(NULL) + (argc > 1 ? atoi(argv[1]) : 10);
	unsigned long n = 0;
	volatile unsigned long x = 0;
	while (time(NULL) < end) { for (int i = 0; i < 100000; i++) x++; n++; }
	printf("cspin %s: %lu\n", argc > 2 ? argv[2] : "", n / 10);
	return 0;
}
