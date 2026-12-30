/*
 * truncsig: does a signal (default action) end a large growing ftruncate()?
 * Usage: truncsig <dir> <size-MiB> <timer: 0|1> <signal number, 0 = none>
 *        [nocache|attr|append|shrink|debug|inside]
 * nocache: the file is opened with O_NOCACHE. attr: one byte is written at the
 * end of a BFS attribute of that size (below 4096 MiB) instead.
 * append: 1 s after the start, another program appends 4 KiB of zeros to the
 * file. shrink: it opens the file with O_TRUNC instead. debug: the parent is
 * the debugger of the child and drops the signal, so the child must go on.
 * inside: it writes 4 KiB of M 1 MiB before the new end, which must stay.
 * A child grows one file to <size-MiB> with ftruncate() while a caught
 * SIGALRM timer runs every 500 us and a dirty writer keeps the modified-page
 * queue full. After 3 s the parent sends the child the signal (default action)
 * and measures how long the child takes to end (up to 900 s, then SIGKILL).
 */
#include <debugger.h>
#include <errno.h>
#include <fs_attr.h>
#include <fcntl.h>
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <sys/time.h>
#include <sys/wait.h>
#include <time.h>
#include <TypeConstants.h>
#include <unistd.h>

static void
on_alarm(int sig)
{
	(void)sig;
}

static double
now(void)
{
	struct timeval tv;
	gettimeofday(&tv, NULL);
	return tv.tv_sec + tv.tv_usec / 1e6;
}

/* The new part may only hold zeros, or must be gone. */
static void
check(const char* path)
{
	struct stat st;
	struct attr_info info;
	static char buffer[1 << 20];
	long long bad = 0;
	ssize_t bytes, i;
	int fd = open(path, O_RDONLY);
	if (fd < 0 || fstat(fd, &st) != 0) {
		printf("CHECK can't open the file\n");
		return;
	}
	while ((bytes = read(fd, buffer, sizeof(buffer))) > 0) {
		for (i = 0; i < bytes; i++)
			bad += buffer[i] != 0;
	}
	if (fs_stat_attr(fd, "truncsig", &info) == 0)
		printf("CHECK attribute size %lld\n", (long long)info.size);
	close(fd);
	printf("CHECK size %lld, not zero %lld, last read %d\n",
		(long long)st.st_size, bad, (int)bytes);
}

/* The other program that changes the size during the fill. */
static pid_t
start_racer(const char* path, const char* mode, off_t size)
{
	int append = strcmp(mode, "append") == 0;
	int inside = strcmp(mode, "inside") == 0;
	static char zeros[4096];
	double start;
	int fd;
	pid_t racer = fork();
	if (racer != 0)
		return racer;
	sleep(1);
	start = now();
	fd = open(path, O_WRONLY | (append ? O_APPEND : inside ? 0 : O_TRUNC));
	if (inside)
		memset(zeros, 0x4d, 4096);
	if (fd < 0 || (append && write(fd, zeros, 4096) != 4096))
		_exit(1);
	if (inside && pwrite(fd, zeros, 4096, size - (1 << 20)) != 4096)
		_exit(1);
	close(fd);
	printf("RACER done after %.2f s\n", now() - start);
	fflush(stdout);
	_exit(0);
}

/* Lets the child go on, but without the signal. */
static int
debug_step(port_id port)
{
	debug_debugger_message_data message;
	debug_nub_continue_thread reply;
	int32 code;
	int dropped = 0;
	ssize_t size = read_port_etc(port, &code, &message, sizeof(message),
		B_RELATIVE_TIMEOUT, 20000);
	if (size < 0)
		return 0;
	if (code == B_DEBUGGER_MESSAGE_SIGNAL_RECEIVED) {
		dropped = message.signal_received.signal == SIGINT;
		if (dropped)
			printf("DEBUGGER drops signal %d\n", SIGINT);
	}
	if (message.origin.nub_port < 0)
		return dropped;
	reply.thread = message.origin.thread;
	reply.handle_event = dropped ? B_THREAD_DEBUG_IGNORE_EVENT
		: B_THREAD_DEBUG_HANDLE_EVENT;
	reply.single_step = 0;
	write_port(message.origin.nub_port, B_DEBUG_MESSAGE_CONTINUE_THREAD, &reply,
		sizeof(reply));
	return dropped;
}

int
main(int argc, char** argv)
{
	char path[1024], dirty[1024];
	pid_t writer, child, racer = -1;
	port_id port = -1, nub;
	debug_nub_set_team_flags flags;
	int racerStatus = 0;
	double start, end;
	int status, i;
	const char* mode = argc == 6 ? argv[5] : "cached";

	if (argc != 5 && argc != 6) {
		fprintf(stderr, "usage: %s <dir> <size-MiB> <timer> <signal> [mode]\n", argv[0]);
		return 2;
	}
	snprintf(path, sizeof(path), "%s/truncsig-file", argv[1]);
	snprintf(dirty, sizeof(dirty), "%s/truncsig-dirty", argv[1]);

	writer = fork();
	if (writer == 0) {
		char* buffer = malloc(1 << 20);
		memset(buffer, 0x5a, 1 << 20);
		for (;;) {
			int fd = open(dirty, O_WRONLY | O_CREAT | O_TRUNC, 0644);
			if (fd < 0)
				_exit(1);
			for (i = 0; i < 256; i++) {
				if (write(fd, buffer, 1 << 20) < 0)
					break;
			}
			close(fd);
		}
	}
	sleep(2);

	child = fork();
	if (child == 0) {
		struct sigaction action;
		struct itimerval timer;
		int fd;
		memset(&action, 0, sizeof(action));
		action.sa_handler = on_alarm;
		sigemptyset(&action.sa_mask);
		sigaction(SIGALRM, &action, NULL);
		signal(SIGINT, SIG_DFL);
		signal(SIGTERM, SIG_DFL);
		timer.it_interval.tv_sec = 0;
		timer.it_interval.tv_usec = 500;
		timer.it_value = timer.it_interval;
		if (atoi(argv[3]))
			setitimer(ITIMER_REAL, &timer, NULL);
		fd = open(path, O_RDWR | O_CREAT | O_TRUNC
			| (strcmp(mode, "nocache") == 0 ? O_NOCACHE : 0), 0644);
		if (fd < 0)
			_exit(3);
		if (strcmp(mode, "attr") == 0) {
			if (fs_write_attr(fd, "truncsig", B_RAW_TYPE,
					((off_t)atoi(argv[2]) << 20) - 1, "", 1) != 1)
				_exit(errno == EINTR ? 4 : 5);
			_exit(0);
		}
		if (ftruncate(fd, (off_t)atoi(argv[2]) << 20) != 0)
			_exit(errno == EINTR ? 4 : 5);
		_exit(0);
	}

	if (strcmp(mode, "append") == 0 || strcmp(mode, "shrink") == 0
		|| strcmp(mode, "inside") == 0)
		racer = start_racer(path, mode, (off_t)atoi(argv[2]) << 20);
	if (strcmp(mode, "debug") == 0) {
		port = create_port(20, "truncsig debugger");
		nub = install_team_debugger(child, port);
		flags.flags = B_TEAM_DEBUG_SIGNALS;
		if (nub < 0 || write_port(nub, B_DEBUG_MESSAGE_SET_TEAM_FLAGS, &flags,
				sizeof(flags)) != B_OK)
			printf("DEBUGGER FAILED\n");
	}

	start = now();
	usleep(getenv("SIGDELAY") != NULL ? atoi(getenv("SIGDELAY")) * 1000 : 3000000);
	if (waitpid(child, &status, WNOHANG) == child) {
		kill(writer, SIGKILL);
		waitpid(writer, NULL, 0);
		unlink(path);
		unlink(dirty);
		printf("NOT REACHED: the fill ended before the signal, %s %d\n",
			WIFSIGNALED(status) ? "signal" : "exit",
			WIFSIGNALED(status) ? WTERMSIG(status) : WEXITSTATUS(status));
		return 3;
	}
	if (atoi(argv[4])) {
		start = now();
		kill(child, atoi(argv[4]));
	}
	for (;;) {
		pid_t done = waitpid(child, &status, WNOHANG);
		if (done == child)
			break;
		if (now() - start > 900) {
			kill(child, SIGKILL);
			waitpid(child, &status, 0);
			break;
		}
		if (port >= 0)
			debug_step(port);
		else
			usleep(20000);
	}
	end = now();
	if (racer > 0) {
		waitpid(racer, &racerStatus, 0);
		if (racerStatus != 0)
			printf("RACER FAILED\n");
	}
	kill(writer, SIGKILL);
	waitpid(writer, NULL, 0);
	check(path);
	unlink(path);
	unlink(dirty);

	printf("TRUNCSIG %s %s MiB timer %s signal %s: ended after %.2f s, "
		"%s %d\n", mode, argv[2], argv[3], argv[4], end - start,
		WIFSIGNALED(status) ? "signal" : "exit",
		WIFSIGNALED(status) ? WTERMSIG(status) : WEXITSTATUS(status));
	return 0;
}
