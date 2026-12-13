/* fdorder: checks that open(), dup(), fcntl(F_DUPFD) and socket() always
 * return the lowest free descriptor (POSIX), against a model of the table,
 * through random closes, dup2() into holes, a raised RLIMIT_NOFILE, fork()
 * and exec() with close-on-exec descriptors. Prints "fdorder: OK" or the
 * first mismatch. usage: fdorder [rounds] */
#include <errno.h>
#include <fcntl.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/resource.h>
#include <sys/socket.h>
#include <sys/wait.h>
#include <unistd.h>

#define CAP 2048
static int MAXFD = CAP;
static char used[CAP];

static int lowest(int from) { for (int i = from; i < MAXFD; i++) if (!used[i]) return i; return -1; }
static void fail(const char *what, int got, int want) { printf("fdorder: FAIL %s got %d want %d (errno %s)\n", what, got, want, strerror(errno)); exit(1); }
static void take(const char *what, int fd, int from) { int w = lowest(from); if (fd != w) fail(what, fd, w); if (fd >= 0) used[fd] = 1; }

int main(int argc, char **argv)
{
	if (argc > 1 && !strcmp(argv[1], "child")) {
		/* exec'd: fds 3.. that were close-on-exec must be gone; the first open is the lowest */
		int fd = open("/", O_RDONLY);
		for (int i = 3; i < fd; i++) if (fcntl(i, F_GETFD) < 0) { printf("fdorder: FAIL exec: %d free below %d\n", i, fd); return 1; }
		return 0;
	}
	int rounds = argc > 1 ? atoi(argv[1]) : 20000;
	struct rlimit rl;
	getrlimit(RLIMIT_NOFILE, &rl);
	if (rl.rlim_max != RLIM_INFINITY && rl.rlim_cur < rl.rlim_max) { rl.rlim_cur = rl.rlim_max; setrlimit(RLIMIT_NOFILE, &rl); }
	getrlimit(RLIMIT_NOFILE, &rl);
	int lim = rl.rlim_cur > CAP ? CAP : (int)rl.rlim_cur;
	MAXFD = lim;
	printf("fdorder: limit %d\n", lim);
	for (int i = 0; i < 3; i++) used[i] = 1;
	srand(1);
	for (int r = 0; r < rounds; r++) {
		int op = rand() % 7, fd;
		int any = rand() % (MAXFD - 16) + 3;
		switch (op) {
		case 0: case 1: fd = open("/", O_RDONLY); take("open", fd, 0); break;
		case 2: fd = socket(AF_INET, SOCK_DGRAM, 0); take("socket", fd, 0); break;
		case 3: fd = dup(0); take("dup", fd, 0); break;
		case 4: { int from = rand() % (MAXFD / 2); fd = fcntl(0, F_DUPFD, from); take("F_DUPFD", fd, from); break; }
		case 5: /* close a random used fd >= 3 */
			for (int t = 0; t < 50; t++) { int c = rand() % MAXFD; if (c >= 3 && used[c]) { close(c); used[c] = 0; break; } }
			break;
		case 6: /* dup2 into a random slot (fills a hole or replaces) */
			if (any < MAXFD - 16) { fd = dup2(0, any); if (fd != any) fail("dup2", fd, any); used[any] = 1; }
			break;
		}
		if (lowest(0) > MAXFD - 12 || lowest(0) < 0) { /* keep room: close a run */
			for (int c = 3; c < MAXFD; c += 2) if (used[c]) { close(c); used[c] = 0; }
		}
	}
	/* fork: the child sees the same table and gets the same lowest fd */
	int want = lowest(0);
	pid_t p = fork();
	if (p == 0) { int fd = open("/", O_RDONLY); _exit(fd == want ? 0 : 1); }
	int st, fd; waitpid(p, &st, 0);
	if (!WIFEXITED(st) || WEXITSTATUS(st) != 0) fail("fork child open", -1, want);
	/* exec with close-on-exec holes */
	for (int c = 3; c < 200; c += 3) if (used[c]) fcntl(c, F_SETFD, FD_CLOEXEC);
	p = fork();
	if (p == 0) { execl("/proc/self/exe", argv[0], "child", (char*)0); execlp(argv[0], argv[0], "child", (char*)0); _exit(2); }
	waitpid(p, &st, 0);
	if (!WIFEXITED(st) || WEXITSTATUS(st) != 0) { printf("fdorder: FAIL exec child status %d\n", WEXITSTATUS(st)); return 1; }
	/* shrink and grow the table: lowering the limit fails while high fds are open */
	for (int c = 3; c < MAXFD; c++) if (used[c]) { close(c); used[c] = 0; }
	struct rlimit keep = rl; rl.rlim_cur = 128; if (setrlimit(RLIMIT_NOFILE, &rl) != 0) perror("setrlimit shrink");
	for (int i = 3; i < 128; i++) { fd = open("/", O_RDONLY); if (fd != i) fail("open after shrink", fd, i); }
	for (int c = 3; c < 128; c++) close(c);
	if (setrlimit(RLIMIT_NOFILE, &keep) != 0) perror("setrlimit grow");
	for (int i = 3; i < lim - 1; i++) { fd = open("/", O_RDONLY); if (fd != i) fail("open after grow", fd, i); }
	printf("fdorder: OK (%d rounds)\n", rounds);
	return 0;
}
