/*
 * rngstat: reads N MiB from a file (default /dev/urandom) and reports the
 * read speed, a chi-square over byte values (255 degrees of freedom: about
 * 255 +- 23 for random data), the share of one bits and the serial
 * correlation of consecutive bytes (about 0 for random data).
 * Usage: rngstat [MiB] [file]
 */
#include <OS.h>
#include <fcntl.h>
#include <math.h>
#include <stdio.h>
#include <stdlib.h>
#include <unistd.h>

int
main(int argc, char** argv)
{
	int mib = argc > 1 ? atoi(argv[1]) : 16;
	const char* path = argc > 2 ? argv[2] : "/dev/urandom";
	int fd = open(path, O_RDONLY);
	if (fd < 0) {
		perror(path);
		return 1;
	}
	static unsigned char buf[1 << 20];
	double count[256] = { 0 };
	double ones = 0, n = 0, sxy = 0, sx = 0, sxx = 0;
	int prev = -1, first = -1;
	bigtime_t start = system_time();
	for (int m = 0; m < mib; m++) {
		ssize_t got = 0;
		while (got < (ssize_t)sizeof(buf)) {
			ssize_t r = read(fd, buf + got, sizeof(buf) - got);
			if (r <= 0) {
				perror("read");
				return 1;
			}
			got += r;
		}
		for (size_t i = 0; i < sizeof(buf); i++) {
			int b = buf[i];
			count[b]++;
			ones += __builtin_popcount(b);
			if (prev >= 0)
				sxy += (double)prev * b;
			else
				first = b;
			sx += b;
			sxx += (double)b * b;
			prev = b;
			n++;
		}
	}
	bigtime_t elapsed = system_time() - start;
	sxy += (double)prev * first;
	double expected = n / 256, chi = 0;
	for (int i = 0; i < 256; i++)
		chi += (count[i] - expected) * (count[i] - expected) / expected;
	double corr = (n * sxy - sx * sx) / (n * sxx - sx * sx);
	printf("rngstat %s: %d MiB in %.3f s (%.1f MiB/s), chi-square %.1f, "
		"ones %.5f, serial correlation %.6f\n", path, mib, elapsed / 1e6,
		mib / (elapsed / 1e6), chi, ones / (n * 8), corr);
	return 0;
}
