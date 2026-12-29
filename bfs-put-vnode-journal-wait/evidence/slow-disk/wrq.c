/* wrq FILE MB SEED w|c: write (without cutting the file) or compare MB megabytes of a pattern that follows from SEED. */
#include <fcntl.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/time.h>
#include <unistd.h>
#define N (1 << 20)
static uint64_t pat[N / 8], in[N / 8];
static double now(void) { struct timeval t; gettimeofday(&t, NULL); return t.tv_sec * 1000.0 + t.tv_usec / 1000.0; }
int main(int c, char** v)
{
	if (c < 5) return 2;
	int mb = atoi(v[2]), w = v[4][0] == 'w'; uint64_t x = strtoull(v[3], NULL, 10) * 2654435761u + 1;
	for (int i = 0; i < N / 8; i++) { x = x * 6364136223846793005ull + 1442695040888963407ull; pat[i] = x; }
	int fd = open(v[1], w ? O_RDWR | O_CREAT : O_RDONLY, 0644);
	if (fd < 0) { perror("open"); return 1; }
	double t = now();
	for (int m = 0; m < mb; m++) {
		pat[0] = m; pat[N / 16] = ~(uint64_t)m;
		if (w) { if (pwrite(fd, pat, N, (off_t)m * N) != N) { perror("pwrite"); return 1; } }
		else if (pread(fd, in, N, (off_t)m * N) != N || memcmp(in, pat, N) != 0) { printf("differs at MB %d\n", m); return 1; }
	}
	close(fd); printf("%.0f\n", now() - t); return 0;
}
