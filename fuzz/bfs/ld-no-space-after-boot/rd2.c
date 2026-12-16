/* rd.c <file> <seconds> <MiB to leave free>: only reads. read() from a file while memory is short; every result is checked for a count larger
   than asked and for wrong contents. The memory behind each buffer holds 0xEE. Writes no files. */
#include <OS.h>
#include <errno.h>
#include <fcntl.h>
#include <pthread.h>
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/mman.h>
#include <sys/wait.h>
#include <time.h>
#include <unistd.h>
static const char *gFile; static unsigned char *gRef; static size_t gSize; static time_t gEnd; static int gOps, gOver, gShort, gErr, gBad, gSaid, gLow;
#define INC(x) __sync_fetch_and_add(&(x), 1)
static void *work(void *a)
{
	static const size_t S[] = { 65536, 131072, 262144, 1048576, 2097152 }; unsigned r = (long)a + 1; int f = open(gFile, O_RDONLY);
	while (time(NULL) < gEnd) { size_t s = S[rand_r(&r) % 5], o = (size_t)(rand_r(&r) % (gSize / s)) * s; off_t p; ssize_t n;
		unsigned char *b = mmap(NULL, 2 * s, PROT_READ | PROT_WRITE, MAP_PRIVATE | MAP_ANONYMOUS, -1, 0); if (b == MAP_FAILED) { usleep(10000); continue; }
		memset(b + s, 0xee, s); lseek(f, o, SEEK_SET); n = read(f, b, s); p = lseek(f, 0, SEEK_CUR); INC(gOps);
		if (n > (ssize_t)s) { INC(gOver); if (INC(gSaid) < 8) { printf("read of %zu at %zu returned %zd, position moved by %ld\n", s, o, n, (long)(p - o)); fflush(stdout); } n = s; }
		else if (n < 0) { INC(gErr); if (INC(gSaid) < 8) { printf("read of %zu: %s\n", s, strerror(errno)); fflush(stdout); } n = 0; } else if (n < (ssize_t)s) INC(gShort);
		if (memcmp(b, gRef + o, n)) { size_t k, pages = 0, zero = 0, part = 0, first = 0, last = 0, pg = n / 4096, sh = 0; unsigned char *w = malloc(n); INC(gBad); memcpy(w, b, n);
			for (k = 0; k < pg; k++) if (memcmp(w + k * 4096, gRef + o + k * 4096, 4096)) { size_t j, z = 0, d = 0, m; for (j = 0; j < 4096; j++) { z += w[k * 4096 + j] == 0; d += w[k * 4096 + j] != gRef[o + k * 4096 + j]; } if (!pages++) first = k; last = k; zero += z == 4096; part += d < 3900; for (m = 0; m + 4096 <= gSize; m += 4096) if (z != 4096 && !memcmp(w + k * 4096, gRef + m, 4096)) { sh++; break; } }
			n = pread(f, b, s, o);
			if (INC(gSaid) < 40) { printf("WRONG: read of %zu at %zu: %zu of %zu pages wrong, pages %zu to %zu, %zu all 0, %zu another page of the file, %zu only partly; read again: %s\n", s, o, pages, pg, first, last, zero, sh, part, n == (ssize_t)s && !memcmp(b, gRef + o, s) ? "right" : "WRONG"); fflush(stdout); } free(w); }
		munmap(b, 2 * s); }
	return NULL;
}
int main(int c, char **v)
{
	pthread_t t[4]; long i; pid_t h; int f; system_info si; size_t o, leave = (size_t)atoi(v[3]) << 20; ssize_t n; gFile = v[1];
	f = open(gFile, O_RDONLY); gSize = lseek(f, 0, SEEK_END); gRef = malloc(gSize); for (o = 0; o < gSize; o += n) if ((n = pread(f, gRef + o, 65536, o)) <= 0) return 2; close(f); mlock(gRef, gSize);
	gEnd = time(NULL) + atoi(v[2]); h = fork(); if (h < 0) { perror("fork"); return 2; }
	if (h == 0) { for (;;) { size_t hog; char *m; get_system_info(&si); hog = (si.max_pages - si.used_pages) * 4096ull; hog = hog > leave ? hog - leave : 0; m = malloc(hog); if (!m) { puts("HOG: no memory"); fflush(stdout); sleep(1); continue; }
		for (o = 0; o < hog; o += 4096) m[o] = 1; sleep(2); free(m); usleep(500000); if (time(NULL) > gEnd + 5) _exit(0); } }
	for (i = 0; i < 4; i++) pthread_create(&t[i], NULL, work, (void *)i);
	{ uint64 min = ~0ull; while (time(NULL) < gEnd) { get_system_info(&si); if (si.max_pages - si.used_pages < min) min = si.max_pages - si.used_pages; usleep(200000); } gLow = min / 256; }
	for (i = 0; i < 4; i++) pthread_join(t[i], NULL); kill(h, SIGKILL); waitpid(h, NULL, 0);
	printf("READ: %d requests, LARGER THAN ASKED %d, short %d, errors %d, wrong contents %d; least free memory %d MiB\n", gOps, gOver, gShort, gErr, gBad, gLow); return 0;
}
