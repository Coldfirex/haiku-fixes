/* locklk.c: race fcntl(F_SETLK)/flock() in one thread against close() of the
 * same fd in another. A lock installed after the close is never released:
 * a child process then can't take the lock although no fd is open.
 * usage: locklk <file> <rounds> <posix|flock>  -> prints LEAKED n of rounds
 */
#include <fcntl.h>
#include <pthread.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/file.h>
#include <sys/wait.h>
#include <unistd.h>

static volatile int gFd = -1, gGo = 0, gPosix = 1;

static void* locker(void* arg)
{
	(void)arg;
	while (!gGo)
		;
	int fd = gFd;
	if (gPosix) {
		struct flock fl = { 0 };
		fl.l_type = F_WRLCK; fl.l_whence = SEEK_SET; fl.l_len = 0;
		fcntl(fd, F_SETLK, &fl);
	} else
		flock(fd, LOCK_EX | LOCK_NB);
	return NULL;
}

/* 1 if another process can take the lock now */
static int free_now(const char* path)
{
	pid_t p = fork();
	if (p == 0) {
		int fd = open(path, O_RDWR);
		int ok;
		if (gPosix) {
			struct flock fl = { 0 };
			fl.l_type = F_WRLCK; fl.l_whence = SEEK_SET; fl.l_len = 0;
			ok = fcntl(fd, F_SETLK, &fl) == 0;
		} else
			ok = flock(fd, LOCK_EX | LOCK_NB) == 0;
		_exit(ok ? 0 : 1);
	}
	int st;
	waitpid(p, &st, 0);
	return WIFEXITED(st) && WEXITSTATUS(st) == 0;
}

int main(int argc, char** argv)
{
	if (argc < 4)
		return 2;
	const char* path = argv[1];
	int rounds = atoi(argv[2]), leaked = 0;
	gPosix = strcmp(argv[3], "posix") == 0;
	for (int i = 0; i < rounds; i++) {
		gFd = open(path, O_RDWR | O_CREAT, 0644);
		gGo = 0;
		pthread_t t;
		pthread_create(&t, NULL, locker, NULL);
		gGo = 1;
		for (volatile int s = 0; s < (i % 64) * 10; s++)
			;
		close(gFd);
		pthread_join(t, NULL);
		/* nothing is open now; any lock left is leaked */
		if (!free_now(path)) {
			leaked++;
			if (leaked == 1)
				printf("first leak in round %d\n", i);
			/* the leaked lock stays on this vnode: use a new file */
			char next[512];
			snprintf(next, sizeof(next), "%s.%d", argv[1], i);
			path = strdup(next);
		}
	}
	printf("LEAKED %d of %d (%s)\n", leaked, rounds, gPosix ? "posix" : "flock");
	return 0;
}
