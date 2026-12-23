/*
 * f5r2 <mode> <fifo> [threads]: poll() on a FIFO while its volume is
 * unmounted by force (run "unmount -f" from outside), then close().
 *
 *   plain    a = open(), poll(a) for 30 s, close(a)
 *   dup      a = open(), b = dup(a), poll(b) for 30 s, close(b), close(a)
 *   fork     a = open(), fork(); the child polls the inherited a for 30 s
 *            and closes it, the parent polls a dup() of it, then closes
 *   loop     N threads poll(a) in a tight loop with a 1 ms timeout until
 *            POLLNVAL or an error (max 40 s), then close(a)
 *   forkloop like loop, with N threads in a forked child on the inherited
 *            descriptor and N threads in the parent on a dup() of it
 *
 * <fifo> may also be a regular file (poll() reports it ready at once).
 * Prints one line per poller and "done" at the end. Exit 0 if every poller
 * saw POLLNVAL (or an error) and every close() returned.
 * Built as C or C++ (gcc2: -x c++).
 */
#include <errno.h>
#include <fcntl.h>
#include <poll.h>
#include <pthread.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/time.h>
#include <sys/wait.h>
#include <unistd.h>

static int sFd;
static int sBad;

static double
now(void)
{
	struct timeval tv;
	gettimeofday(&tv, NULL);
	return tv.tv_sec + tv.tv_usec / 1e6;
}

static int
poll_once(const char* who, int fd, int timeout)
{
	struct pollfd p;
	double start = now();
	int r;
	p.fd = fd;
	p.events = POLLIN;
	p.revents = 0;
	r = poll(&p, 1, timeout);
	printf("%s: poll(fd %d) = %d revents 0x%x errno %d after %.2f s\n", who,
		fd, r, p.revents, r < 0 ? errno : 0, now() - start);
	fflush(stdout);
	/* 1: woken up as expected (POLLNVAL or an error) */
	if (r < 0 || (p.revents & POLLNVAL) != 0)
		return 1;
	return 0;
}

static void*
looper(void* arg)
{
	long id = (long)arg;
	long count = 0;
	double end = now() + 40;
	struct pollfd p;
	int r;
	while (now() < end) {
		p.fd = sFd;
		p.events = POLLIN;
		p.revents = 0;
		r = poll(&p, 1, 1);
		count++;
		if (r < 0 || (p.revents & POLLNVAL) != 0) {
			printf("looper %d.%ld: ended after %ld polls: r %d revents "
				"0x%x errno %d\n", (int)getpid(), id, count, r, p.revents,
				r < 0 ? errno : 0);
			fflush(stdout);
			return NULL;
		}
	}
	printf("looper %d.%ld: still valid after 40 s (%ld polls)\n",
		(int)getpid(), id, count);
	fflush(stdout);
	sBad++;
	return NULL;
}

static void
run_loopers(int fd, int n)
{
	pthread_t threads[64];
	long i;
	sFd = fd;
	for (i = 0; i < n; i++)
		pthread_create(&threads[i], NULL, looper, (void*)i);
	for (i = 0; i < n; i++)
		pthread_join(threads[i], NULL);
}

static void
do_close(const char* who, int fd)
{
	int r = close(fd);
	printf("%s: close(%d) = %d errno %d\n", who, fd, r, r < 0 ? errno : 0);
	fflush(stdout);
}

int
main(int argc, char** argv)
{
	int a, b, n, status;
	pid_t child;
	if (argc < 3) {
		fprintf(stderr, "usage: f5r2 plain|dup|fork|loop|forkloop <file> "
			"[threads]\n");
		return 2;
	}
	n = argc > 3 ? atoi(argv[3]) : 4;
	if (n < 1 || n > 64)
		n = 4;
	a = open(argv[2], O_RDWR);
	if (a < 0) {
		perror("open");
		return 2;
	}

	if (strcmp(argv[1], "plain") == 0) {
		if (!poll_once("plain", a, 30000))
			sBad++;
		do_close("plain", a);
	} else if (strcmp(argv[1], "dup") == 0) {
		b = dup(a);
		if (!poll_once("dup", b, 30000))
			sBad++;
		do_close("dup b", b);
		do_close("dup a", a);
	} else if (strcmp(argv[1], "fork") == 0) {
		child = fork();
		if (child == 0) {
			int bad = !poll_once("child", a, 30000);
			do_close("child", a);
			_exit(bad);
		}
		b = dup(a);
		if (!poll_once("parent", b, 30000))
			sBad++;
		waitpid(child, &status, 0);
		if (!WIFEXITED(status) || WEXITSTATUS(status) != 0)
			sBad++;
		do_close("parent b", b);
		do_close("parent a", a);
	} else if (strcmp(argv[1], "loop") == 0) {
		run_loopers(a, n);
		do_close("loop", a);
	} else if (strcmp(argv[1], "forkloop") == 0) {
		child = fork();
		if (child == 0) {
			run_loopers(a, n);
			do_close("child", a);
			_exit(sBad != 0);
		}
		b = dup(a);
		run_loopers(b, n);
		waitpid(child, &status, 0);
		if (!WIFEXITED(status) || WEXITSTATUS(status) != 0)
			sBad++;
		do_close("parent b", b);
		do_close("parent a", a);
	} else {
		fprintf(stderr, "unknown mode %s\n", argv[1]);
		return 2;
	}
	printf("done, %d bad\n", sBad);
	return sBad != 0;
}
