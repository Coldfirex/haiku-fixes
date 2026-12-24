/*
 * Two FIFO checks, each against what POSIX, Linux and FreeBSD do:
 * 1. A blocking open(O_WRONLY) of a FIFO without a reader must not fail
 *    with EINTR when a child exits and SIGCHLD has its default action
 *    (ignore). A SIGALRM handler with SA_RESTART-less flags ends the wait
 *    after 2 s, so a correct system prints "EINTR from SIGALRM" only.
 * 2. A reader that opens a FIFO O_RDONLY | O_NONBLOCK before any writer
 *    has opened it: poll() for POLLIN must not report anything (Linux,
 *    FreeBSD); RenkuOS reports POLLHUP and read() returns 0 (EOF).
 * 3. and 4. must keep working: POLLHUP for a reader once its writer left,
 *    for a FIFO and for pipe().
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
	/* 3: reader opened while a writer is open: POLLHUP once it leaves */
	snprintf(path, sizeof(path), "/tmp/fifoeintr-%d-3", (int)getpid());
	unlink(path);
	mkfifo(path, 0600);
	fd = open(path, O_RDONLY | O_NONBLOCK);
	int w = open(path, O_WRONLY | O_NONBLOCK);
	int fd2 = open(path, O_RDONLY | O_NONBLOCK);
	close(w);
	struct pollfd p3 = { fd2, POLLIN, 0 };
	n = poll(&p3, 1, 200);
	if (w >= 0 && n == 1 && (p3.revents & POLLHUP) != 0) {
		printf("check 3: OK, POLLHUP after the writer left\n");
	} else {
		printf("check 3: FAIL, writer fd %d, poll %d revents 0x%x\n", w, n,
			p3.revents);
		bad = 1;
	}
	close(fd2);
	close(fd);
	unlink(path);

	/* 4: pipe(): POLLHUP on the read end once the write end is closed */
	int pfd[2];
	if (pipe(pfd) == 0) {
		struct pollfd p4 = { pfd[0], POLLIN, 0 };
		int before = poll(&p4, 1, 0);
		close(pfd[1]);
		p4.revents = 0;
		n = poll(&p4, 1, 200);
		if (before == 0 && n == 1 && (p4.revents & POLLHUP) != 0) {
			printf("check 4: OK, pipe read end quiet, then POLLHUP\n");
		} else {
			printf("check 4: FAIL, poll before %d, after %d revents 0x%x\n",
				before, n, p4.revents);
			bad = 1;
		}
		close(pfd[0]);
	}
	return bad;
}
