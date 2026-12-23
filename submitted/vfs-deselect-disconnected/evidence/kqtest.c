/*
 * kqtest: the two cases of 12akakor's #1801 review (comment 8002205028).
 *
 *   kqtest exit <file>
 *	A child opens <file>, registers it in a kqueue and exits without
 *	closing anything. The caller then unmounts the volume without -f: it
 *	must not be busy.
 *   kqtest exec <file> [rounds]
 *	Opens <file> close-on-exec, registers it in a kqueue (kqueue
 *	descriptors survive exec) and execs itself. The new image opens
 *	<file> again, which gets the same descriptor number, and closes it;
 *	that repeats [rounds] times (default 100), then the queue is polled.
 *
 * Exit status 0 when every step behaved; prints one line per check.
 */
#include <errno.h>
#include <fcntl.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/event.h>
#include <sys/wait.h>
#include <unistd.h>


static int
register_read(int kq, int fd)
{
	struct kevent event;
	EV_SET(&event, fd, EVFILT_READ, EV_ADD, 0, 0, NULL);
	if (kevent(kq, &event, 1, NULL, 0, NULL) != 0) {
		printf("kevent(EV_ADD fd %d): %s\n", fd, strerror(errno));
		return -1;
	}
	return 0;
}


static int
case_exit(const char* file)
{
	pid_t child = fork();
	if (child < 0) {
		perror("fork");
		return 1;
	}
	if (child == 0) {
		int fd = open(file, O_RDONLY);
		int kq = kqueue();
		if (fd < 0 || kq < 0 || register_read(kq, fd) != 0)
			_exit(2);
		_exit(0);
			// nothing closed: the exit closes fd and kq
	}

	int status;
	if (waitpid(child, &status, 0) != child) {
		perror("waitpid");
		return 1;
	}
	if (!WIFEXITED(status) || WEXITSTATUS(status) != 0) {
		printf("exit: child failed (status %#x)\n", status);
		return 1;
	}
	printf("exit: child registered %s and exited\n", file);
	return 0;
}


static int
case_exec(const char* self, const char* file, int rounds)
{
	int fd = open(file, O_RDONLY | O_CLOEXEC);
	int kq = kqueue();
	if (fd < 0 || kq < 0) {
		printf("exec: open/kqueue: %s\n", strerror(errno));
		return 1;
	}
	if (register_read(kq, fd) != 0)
		return 1;

	char kqArg[16], fdArg[16], roundsArg[16];
	snprintf(kqArg, sizeof(kqArg), "%d", kq);
	snprintf(fdArg, sizeof(fdArg), "%d", fd);
	snprintf(roundsArg, sizeof(roundsArg), "%d", rounds);
	execl(self, self, "exec-child", file, kqArg, fdArg, roundsArg,
		(char*)NULL);
	printf("exec: execl: %s\n", strerror(errno));
	return 1;
}


static int
case_exec_child(const char* file, int kq, int oldFD, int rounds)
{
	int bad = 0;

	if (fcntl(oldFD, F_GETFD) != -1 || errno != EBADF) {
		printf("exec-child: close-on-exec fd %d is still open\n", oldFD);
		bad++;
	}
	if (fcntl(kq, F_GETFD) == -1) {
		printf("exec-child: kqueue fd %d did not survive exec\n", kq);
		bad++;
	}

	for (int i = 0; i < rounds; i++) {
		int fd = open(file, O_RDONLY);
		if (fd < 0) {
			printf("exec-child: open: %s\n", strerror(errno));
			return 1;
		}
		if (i == 0) {
			printf("exec-child: new descriptor %d (old one was %d)\n", fd,
				oldFD);
		}
		char c;
		if (read(fd, &c, 1) < 0) {
			printf("exec-child: read fd %d: %s\n", fd, strerror(errno));
			bad++;
		}
		if (close(fd) != 0) {
			printf("exec-child: close fd %d: %s\n", fd, strerror(errno));
			bad++;
		}
	}

	struct kevent events[4];
	struct timespec zero = { 0, 0 };
	int count = kevent(kq, NULL, 0, events, 4, &zero);
	printf("exec-child: %d rounds done, kevent() = %d, bad %d\n", rounds,
		count, bad);
	close(kq);
	return bad != 0;
}


int
main(int argc, char** argv)
{
	if (argc >= 3 && strcmp(argv[1], "exit") == 0)
		return case_exit(argv[2]);
	if (argc >= 3 && strcmp(argv[1], "exec") == 0)
		return case_exec(argv[0], argv[2], argc > 3 ? atoi(argv[3]) : 100);
	if (argc == 6 && strcmp(argv[1], "exec-child") == 0) {
		return case_exec_child(argv[2], atoi(argv[3]), atoi(argv[4]),
			atoi(argv[5]));
	}
	fprintf(stderr, "usage: %s exit <file> | exec <file> [rounds]\n",
		argv[0]);
	return 2;
}
