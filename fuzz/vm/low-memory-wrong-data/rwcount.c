/* rwcount <dir> <seconds> <hog MiB>: read() and write() of 128 KiB must never return more than was asked for,
   nor change the source buffer, also when free pages run low. Every byte that was read is checked. */
#include <errno.h>
#include <fcntl.h>
#include <pthread.h>
#include <signal.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/wait.h>
#include <time.h>
#include <unistd.h>

#define CHUNK (128 * 1024)
#define CHUNKS 256			/* 32 MiB per thread */
#define THREADS 4

static const char* sDir;
static time_t sEnd;
static int sOps, sLong, sShort, sFailed, sWrong, sSource;
static pthread_mutex_t sLock = PTHREAD_MUTEX_INITIALIZER;

static uint32_t value(int t, int c, int i) { return (uint32_t)(i + c * (CHUNK / 4)) * 2654435761u + t * 7919 + 1; }
static void fill(uint32_t* b, int t, int c) { int i; for (i = 0; i < CHUNK / 4; i++) b[i] = value(t, c, i); }
static int wrong(const uint32_t* b, int t, int c) { int i; for (i = 0; i < CHUNK / 4; i++) if (b[i] != value(t, c, i)) return i * 4; return -1; }
static void note(int* counter, const char* what, int t, int c, long n, uint32_t got)
{
	pthread_mutex_lock(&sLock);
	if ((*counter)++ < 5)
		printf("%s: thread %d chunk %d: %ld (value %#x) %s\n", what, t, c, n, (unsigned)got, n < 0 ? strerror(errno) : "");
	pthread_mutex_unlock(&sLock);
}

static void* run(void* arg)
{
	int t = (int)(intptr_t)arg, c, w; unsigned seed = t + 1; char path[512];
	uint32_t* src[CHUNKS]; uint32_t* dst[CHUNKS];
	snprintf(path, sizeof(path), "%s/rwcount.%d", sDir, t);
	int fd = open(path, O_RDWR | O_CREAT | O_TRUNC, 0644);
	if (fd < 0) { perror(path); exit(2); }
	for (c = 0; c < CHUNKS; c++) {
		src[c] = malloc(CHUNK); dst[c] = malloc(CHUNK);
		if (src[c] == NULL || dst[c] == NULL) { puts("no memory"); exit(2); }
		fill(src[c], t, c); memset(dst[c], 0, CHUNK);
		if (pwrite(fd, src[c], CHUNK, (off_t)c * CHUNK) != CHUNK) puts("setup: write count is not what was asked for");
		fill(src[c], t, c);
	}
	while (time(NULL) < sEnd) {
		ssize_t n; c = rand_r(&seed) % CHUNKS;
		if (rand_r(&seed) % 2) {
			uint32_t* b = dst[rand_r(&seed) % CHUNKS];
			n = pread(fd, b, CHUNK, (off_t)c * CHUNK);
			if (n > CHUNK) note(&sLong, "READ TOO LONG", t, c, n, 0);
			else if (n < 0) note(&sFailed, "read failed", t, c, n, 0);
			else if (n < CHUNK) note(&sShort, "read short", t, c, n, 0);
			if (n >= CHUNK && (w = wrong(b, t, c)) >= 0) note(&sWrong, "READ WRONG DATA at", t, c, w, b[w / 4]);
		} else {
			n = pwrite(fd, src[c], CHUNK, (off_t)c * CHUNK);
			if (n > CHUNK) note(&sLong, "WRITE TOO LONG", t, c, n, 0);
			else if (n < 0) note(&sFailed, "write failed", t, c, n, 0);
			else if (n < CHUNK) note(&sShort, "write short", t, c, n, 0);
			if ((w = wrong(src[c], t, c)) >= 0) {
				note(&sSource, "SOURCE CHANGED at", t, c, w, src[c][w / 4]);
				fill(src[c], t, c);
				pwrite(fd, src[c], CHUNK, (off_t)c * CHUNK);
			}
		}
		__sync_fetch_and_add(&sOps, 1);
	}
	close(fd); unlink(path);
	return NULL;
}

int main(int argc, char** argv)
{
	pthread_t th[THREADS]; int i; size_t mib, o; pid_t hog;
	if (argc != 4) { puts("usage: rwcount dir seconds hogMiB"); return 2; }
	sDir = argv[1]; sEnd = time(NULL) + atoi(argv[2]); mib = atoi(argv[3]);
	hog = fork();
	if (hog == 0) {
		time_t end = time(NULL) + atoi(argv[2]) + 120; char* m = malloc(mib << 20); if (m == NULL) { puts("hog: no memory"); _exit(1); }
		for (i = 1; time(NULL) < end; i++) for (o = 0; o < mib << 20; o += 4096) m[o] = i;
		_exit(0);
	}
	if (hog < 0) { perror("fork"); return 2; }
	for (i = 0; i < THREADS; i++) pthread_create(&th[i], NULL, run, (void*)(intptr_t)i);
	for (i = 0; i < THREADS; i++) pthread_join(th[i], NULL);
	kill(hog, SIGKILL); waitpid(hog, NULL, 0);
	printf("ops %d, too long %d, short %d, failed %d, wrong data %d, source changed %d\n", sOps, sLong, sShort, sFailed, sWrong, sSource);
	return sLong || sWrong || sSource ? 1 : 0;
}
