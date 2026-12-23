/* lockw.c: deterministic version. A child holds the lock; a thread waits for
 * it (F_SETLKW or blocking flock) on fd; the main thread closes fd; the child
 * lets go. The waiter then gets a lock on a descriptor that is already closed,
 * which nothing will ever release.
 * usage: lockw <file> <posix|flock>
 */
#include <errno.h>
#include <fcntl.h>
#include <pthread.h>
#include <stdio.h>
#include <string.h>
#include <sys/file.h>
#include <sys/wait.h>
#include <unistd.h>

static int gPosix, gFd, gRet = -2, gErr;

static int lock_fd(int fd, int wait)
{
	if (gPosix) {
		struct flock fl = { 0 };
		fl.l_type = F_WRLCK; fl.l_whence = SEEK_SET; fl.l_len = 0;
		return fcntl(fd, wait ? F_SETLKW : F_SETLK, &fl);
	}
	return flock(fd, LOCK_EX | (wait ? 0 : LOCK_NB));
}

static void* waiter(void* arg)
{
	(void)arg;
	gRet = lock_fd(gFd, 1);
	gErr = errno;
	return NULL;
}

static int try_child(const char* path)
{
	pid_t p = fork();
	if (p == 0) {
		int fd = open(path, O_RDWR);
		_exit(lock_fd(fd, 0) == 0 ? 0 : 1);
	}
	int st;
	waitpid(p, &st, 0);
	return WIFEXITED(st) && WEXITSTATUS(st) == 0;
}

int main(int argc, char** argv)
{
	if (argc < 3)
		return 2;
	const char* path = argv[1];
	gPosix = strcmp(argv[2], "posix") == 0;
	int go[2], done[2];
	pipe(go); pipe(done);
	close(open(path, O_RDWR | O_CREAT, 0644));
	pid_t holder = fork();
	if (holder == 0) {
		int fd = open(path, O_RDWR);
		lock_fd(fd, 0);
		write(done[1], "h", 1);
		char c;
		read(go[0], &c, 1);
		_exit(0);	/* exit releases its lock */
	}
	char c;
	read(done[0], &c, 1);
	gFd = open(path, O_RDWR);
	pthread_t t;
	pthread_create(&t, NULL, waiter, NULL);
	usleep(300000);		/* let the waiter block */
	int cr = close(gFd);
	usleep(100000);
	write(go[1], "g", 1);
	waitpid(holder, NULL, 0);
	pthread_join(t, NULL);
	printf("%s: close %d, waiter got %d (%s), ", argv[2], cr, gRet,
		gRet == 0 ? "lock" : strerror(gErr));
	printf("free for others afterwards: %s\n",
		try_child(path) ? "yes" : "NO (leaked)");
	return 0;
}
