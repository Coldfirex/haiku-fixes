/* low.c <dir> <seconds> <hog MiB>: read() and write() while memory is short. Counts results larger than the request and wrong contents.
   Then a copy loop that, like a simple cp, writes as many bytes as read() reported. */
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
#define FS (16 * 1048576)
#define CB 262144 /* the copy loop's buffer, as in cp */
static const char *gDir; static time_t gEnd;
static int gFileBad, gOps, gOverR, gOverW, gShortR, gShortW, gErr, gBadR, gCopies, gBadCopies, gSaid;
#define INC(x) __sync_fetch_and_add(&(x), 1)
#define SAY(...) do { if (INC(gSaid) < 14) { printf(__VA_ARGS__); fflush(stdout); } } while (0)
static unsigned char at(int t, size_t o) { return ((o * 2654435761u >> 13) ^ (o >> 9) ^ t) | 1; } /* never 0 */
static size_t diff(const unsigned char *b, int t, size_t o, size_t n, size_t *first, size_t *zero) { size_t i, c = 0; *zero = 0; for (i = 0; i < n; i++) if (b[i] != at(t, o + i)) { if (!c++) *first = i; *zero += b[i] == 0; } return c; }
/* read the wrong range again in 4 KiB steps (never past the cache): is the file itself wrong? */
static const char *again(int f, int t, size_t o, size_t n) { unsigned char p[4096]; size_t i, a, z, bad = 0; for (i = 0; i + 4096 <= n; i += 4096) if (pread(f, p, 4096, o + i) != 4096 || diff(p, t, o + i, 4096, &a, &z)) bad++; if (bad) INC(gFileBad); return bad ? "THE FILE IS WRONG" : "the file is right"; }

static void *work(void *a)
{
	int t = (int)(long)a, f; char p[1024], q[1024]; static const size_t S[] = { 32768, 65536, 131072, 262144, 1048576, 2097152 }; unsigned r = t + 1; size_t o, i, first = 0, z;
	sprintf(p, "%s/low%d", gDir, t); sprintf(q, "%s/copy%d", gDir, t);
	while (time(NULL) < gEnd) {
		size_t s = S[rand_r(&r) % 6]; unsigned char *b; ssize_t n;
		f = open(p, O_CREAT | O_TRUNC | O_RDWR, 0644);
		for (o = 0; o < FS; o += s) { b = mmap(NULL, 2 * s, PROT_READ | PROT_WRITE, MAP_PRIVATE | MAP_ANONYMOUS, -1, 0); if (b == MAP_FAILED) { INC(gErr); usleep(10000); o -= s; continue; }
			for (i = 0; i < s; i++) b[i] = at(t, o + i);
			if (rand_r(&r) % 4 == 0) usleep(20000);
			n = pwrite(f, b, s, o); INC(gOps);
			if (n > (ssize_t)s) { INC(gOverW); SAY("write of %zu returned %zd\n", s, n); } else if (n < 0) { INC(gErr); SAY("write of %zu: %s\n", s, strerror(errno)); } else if (n < (ssize_t)s) INC(gShortW);
			if (n != (ssize_t)s) { for (i = 0; i < s; i++) b[i] = at(t, o + i); size_t d = 0; while (d < s && (n = pwrite(f, b + d, 4096, o + d)) > 0) d += n; }
			munmap(b, 2 * s); }
		for (o = 0; o < FS; o += s) { b = mmap(NULL, 2 * s, PROT_READ | PROT_WRITE, MAP_PRIVATE | MAP_ANONYMOUS, -1, 0); if (b == MAP_FAILED) { INC(gErr); usleep(10000); o -= s; continue; }
			n = pread(f, b, s, o); INC(gOps);
			if (n > (ssize_t)s) { INC(gOverR); SAY("read of %zu returned %zd\n", s, n); n = s; } else if (n < 0) { INC(gErr); SAY("read of %zu: %s\n", s, strerror(errno)); n = 0; } else if (n < (ssize_t)s) INC(gShortR);
			if ((i = diff(b, t, o, n, &first, &z))) { const char *w = again(f, t, o, s); INC(gBadR); SAY("read at %zu, %zu bytes: %zu wrong from +%zu, %zu of them 0; %s\n", o, s, i, first, z, w); }
			munmap(b, 2 * s); }
		{ int g = open(q, O_CREAT | O_TRUNC | O_RDWR, 0644); unsigned char *c = mmap(NULL, 2 * CB, PROT_READ | PROT_WRITE, MAP_PRIVATE | MAP_ANONYMOUS, -1, 0); memset(c + CB, 0xee, CB); /* never in the data */ lseek(f, 0, SEEK_SET); while ((n = read(f, c, CB)) > 0) { if (n > CB) { INC(gOverR); SAY("copy: read of %d returned %zd\n", CB, n); } ssize_t w = 0, k; while (w < n && (k = write(g, c + w, n - w)) > 0) w += k; } INC(gCopies);
			munmap(c, 2 * CB); b = malloc(65536); z = 0; i = 0; { size_t bad = 0, zz = 0, at0 = 0, zt, ee = 0, j; for (o = 0; o < FS; o += 65536) { n = pread(g, b, 65536, o); if (n != 65536) { bad += 65536; continue; } i = diff(b, t, o, 65536, &first, &zt); if (i && !bad) at0 = o + first; bad += i; zz += zt; for (j = 0; i && j < 65536; j++) ee += b[j] == 0xee; }
			if (bad) { const char *w = again(f, t, 0, FS); INC(gBadCopies); SAY("copy: %zu wrong bytes from %zu, %zu of them 0, %zu from behind the buffer, size %ld; source: %s\n", bad, at0, zz, ee, (long)lseek(g, 0, SEEK_END), w); } } free(b); close(g); }
		close(f);
	}
	return NULL;
}
int main(int c, char **v)
{
	pthread_t t[4]; long i; pid_t h; size_t hog = (size_t)atoi(v[3]) << 20; gDir = v[1]; gEnd = time(NULL) + atoi(v[2]);
	h = fork(); if (h < 0) { perror("fork"); return 2; }
	if (h == 0) { for (;;) { char *m = malloc(hog); size_t o; if (!m) { puts("HOG: no memory"); fflush(stdout); _exit(1); } for (o = 0; o < hog; o += 4096) m[o] = 1; sleep(2); free(m); sleep(1); } }
	for (i = 0; i < 4; i++) pthread_create(&t[i], NULL, work, (void *)i);
	for (i = 0; i < 4; i++) pthread_join(t[i], NULL);
	kill(h, SIGKILL); waitpid(h, NULL, 0);
	printf("LOW: %d requests; larger than asked: %d reads, %d writes; short: %d reads, %d writes; errors %d; wrong reads %d; copies %d, WRONG COPIES %d; file itself wrong %d\n", gOps, gOverR, gOverW, gShortR, gShortW, gErr, gBadR, gCopies, gBadCopies, gFileBad);
	return 0;
}
