/* vfswalk: VFS reference count stress for the lockless vnode put.
 * N threads on a tree under <root>: stat/open/read/close on random paths
 * (shared directories -> refcount churn on the same vnodes), plus
 * create/rename/unlink/mkdir/rmdir churn, for <seconds>.
 * Errors other than ENOENT/EEXIST/ENOTEMPTY/EBUSY-like volume loss are
 * counted and printed. usage: vfswalk <root> <threads> <seconds> [populate]
 */
#include <OS.h>
#include <dirent.h>
#include <errno.h>
#include <fcntl.h>
#include <pthread.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <unistd.h>

#define NDIR 64
#define NFILE 16

static const char* sRoot;
static volatile int sStop;
static long sOps[64], sBad[64];

static unsigned rnd(unsigned* s) { *s = *s * 1103515245 + 12345; return *s >> 8; }

static int expected(int e)
{
	return e == ENOENT || e == EEXIST || e == ENOTEMPTY || e == ENOTDIR
		|| e == EBUSY || e == EINVAL || e == B_DEV_NOT_READY || e == EIO
		|| e == B_FILE_ERROR || e == EBADF || e == ENODEV;
		/* EIO/EBADF/ENODEV/B_DEV_NOT_READY: volume force-unmounted under us */
}

static void* worker(void* arg)
{
	int id = (int)(long)arg; unsigned s = id * 7919 + 1;
	char p[512], q[512], buf[512];
	while (!sStop) {
		int d = rnd(&s) % NDIR, f = rnd(&s) % NFILE, r = -1;
		snprintf(p, sizeof(p), "%s/d%02d/f%02d", sRoot, d, f);
		struct stat st;
		switch (rnd(&s) % 16) {
			case 0: case 1: case 2: case 3: case 4: case 5:
				r = stat(p, &st); break;
			case 6: case 7: case 8: {
				int fd = open(p, O_RDONLY);
				if (fd >= 0) { read(fd, buf, sizeof(buf)); fstat(fd, &st); close(fd); r = 0; }
				break;
			}
			case 9: {
				int fd = open(p, O_CREAT | O_WRONLY, 0644);
				if (fd >= 0) { write(fd, p, strlen(p)); close(fd); r = 0; }
				break;
			}
			case 10:
				snprintf(q, sizeof(q), "%s/d%02d/f%02d", sRoot, rnd(&s) % NDIR, rnd(&s) % NFILE);
				r = rename(p, q); break;
			case 11:
				r = unlink(p); break;
			case 12:
				snprintf(q, sizeof(q), "%s/d%02d/s%d", sRoot, d, id);
				r = mkdir(q, 0755); if (r == 0) r = rmdir(q); break;
			case 13: {
				snprintf(q, sizeof(q), "%s/d%02d", sRoot, d);
				DIR* dir = opendir(q);
				if (dir) { while (readdir(dir)) ; closedir(dir); r = 0; }
				break;
			}
			case 14: {
				snprintf(q, sizeof(q), "%s/d%02d", sRoot, d);
				int dfd = open(q, O_RDONLY);
				if (dfd >= 0) { r = fstatat(dfd, "f00", &st, 0); if (r < 0 && errno == ENOENT) r = 0; close(dfd); }
				break;
			}
			case 15:
				r = stat(sRoot, &st); break;
		}
		sOps[id]++;
		if (r < 0 && !expected(errno)) {
			if (sBad[id]++ < 5) fprintf(stderr, "t%d: %s: %s\n", id, p, strerror(errno));
		}
	}
	return NULL;
}

int main(int argc, char** argv)
{
	if (argc < 4) { fprintf(stderr, "usage: vfswalk root threads seconds [populate]\n"); return 2; }
	sRoot = argv[1];
	int n = atoi(argv[2]), secs = atoi(argv[3]);
	if (argc > 4) {
		char p[512];
		for (int d = 0; d < NDIR; d++) {
			snprintf(p, sizeof(p), "%s/d%02d", sRoot, d); mkdir(p, 0755);
			for (int f = 0; f < NFILE; f++) {
				snprintf(p, sizeof(p), "%s/d%02d/f%02d", sRoot, d, f);
				int fd = open(p, O_CREAT | O_WRONLY, 0644); if (fd >= 0) { write(fd, p, strlen(p)); close(fd); }
			}
		}
	}
	pthread_t t[64];
	for (int i = 0; i < n && i < 64; i++) pthread_create(&t[i], NULL, worker, (void*)(long)i);
	snooze((bigtime_t)secs * 1000000);
	sStop = 1;
	long ops = 0, bad = 0;
	for (int i = 0; i < n && i < 64; i++) { pthread_join(t[i], NULL); ops += sOps[i]; bad += sBad[i]; }
	printf("vfswalk: %d threads %d s: %ld ops, %ld unexpected errors\n", n, secs, ops, bad);
	return bad ? 1 : 0;
}
