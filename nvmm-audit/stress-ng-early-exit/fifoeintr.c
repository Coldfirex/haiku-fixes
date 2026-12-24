/*
 * Two FIFO checks, each against what POSIX, Linux and FreeBSD do:
 * 1. A blocking open(O_WRONLY) of a FIFO without a reader must not fail
 *    with EINTR when a child exits and SIGCHLD has its default action
 *    (ignore). A SIGALRM handler with SA_RESTART-less flags ends the wait
 *    after 2 s, so a correct system prints "EINTR from SIGALRM" only.
 * 2. A reader that opens a FIFO O_RDONLY | O_NONBLOCK before any writer
 *    has opened it: poll() for POLLIN must not report anything (Linux,
 *    FreeBSD); RenkuOS reports POLLHUP and read() returns 0 (EOF).
 */
#include <errno.h>
#include <fcntl.h>
#include <poll.h>
#include <signal.h>
#include <stdio.h>
#include <string.h>
#include <sys/stat.h>
#include <sys/wait.h>
#include <time.h>
#include <unistd.h>

static volatile sig_atomic_t sGotAlarm;

static void
on_alarm(int sig)
{
	(void)sig;
	sGotAlarm = 1;
}

static double
now(void)
{
	struct timespec ts;
	clock_gettime(CLOCK_MONOTONIC, &ts);
	return ts.tv_sec + ts.tv_nsec / 1e9;
}

int
main(void)
{
	char path[64];
	struct sigaction sa;
	int bad = 0;

	memset(&sa, 0, sizeof(sa));
	sa.sa_handler = on_alarm;
	sigaction(SIGALRM, &sa, NULL);
	signal(SIGCHLD, SIG_DFL);

	/* 1: blocking writer open, child exits after 100 ms */
	snprintf(path, sizeof(path), "/tmp/fifoeintr-%d-1", (int)getpid());
	unlink(path);
	if (mkfifo(path, 0600) != 0) {
		perror("mkfifo");
		return 2;
	}
	pid_t child = fork();
	if (child == 0) {
		usleep(100000);
		_exit(0);
	}
	alarm(2);
	double t = now();
	int fd = open(path, O_WRONLY);
	int err = errno;
	alarm(0);
	if (fd >= 0) {
		printf("check 1: open returned fd %d?\n", fd);
		bad = 1;
	} else if (err == EINTR && sGotAlarm) {
		printf("check 1: OK, EINTR from SIGALRM after %.2f s\n", now() - t);
	} else {
		printf("check 1: FAIL, open failed with %s after %.2f s, "
			"SIGALRM caught %d (SIGCHLD is ignored)\n", strerror(err),
			now() - t, (int)sGotAlarm);
		bad = 1;
	}
	waitpid(child, NULL, 0);
	unlink(path);

	/* 2: reader before any writer */
	snprintf(path, sizeof(path), "/tmp/fifoeintr-%d-2", (int)getpid());
	unlink(path);
	mkfifo(path, 0600);
	fd = open(path, O_RDONLY | O_NONBLOCK);
	struct pollfd p = { fd, POLLIN, 0 };
	int n = poll(&p, 1, 200);
	char buf[8];
	ssize_t r = n > 0 ? read(fd, buf, sizeof(buf)) : -1;
	if (n == 0) {
		printf("check 2: OK, poll waits while no writer has opened\n");
	} else {
		printf("check 2: FAIL, poll returned %d revents 0x%x, read %zd "
			"(a reader that opens first sees EOF)\n", n, p.revents, r);
		bad = 1;
	}
	close(fd);
	unlink(path);
	return bad;
}
