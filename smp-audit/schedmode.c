/*
 * schedmode: check who may change the scheduler mode.
 * As root: switch to the other mode and back (expect B_OK). Then in a child
 * that drops to uid/gid 1000: get_scheduler_mode() works, set_scheduler_mode()
 * to the other mode must fail with B_PERMISSION_DENIED and leave the mode
 * unchanged. Restores the original mode.
 * Usage: schedmode
 */
#include <OS.h>
#include <scheduler.h>
#include <stdio.h>
#include <string.h>
#include <sys/wait.h>
#include <unistd.h>

static int32
other_mode(int32 mode)
{
	return mode == SCHEDULER_MODE_LOW_LATENCY
		? SCHEDULER_MODE_POWER_SAVING : SCHEDULER_MODE_LOW_LATENCY;
}

int
main(void)
{
	int32 start;
	int failures = 0;
	status_t status;
	pid_t child;
	int childStatus;

	setvbuf(stdout, NULL, _IONBF, 0);
		// the child leaves with _exit()
	start = get_scheduler_mode();

	printf("euid %d, mode %d\n", (int)geteuid(), (int)start);

	status = set_scheduler_mode(other_mode(start));
	printf("root: set %d -> %s, mode now %d\n", (int)other_mode(start),
		strerror(status), (int)get_scheduler_mode());
	if (status != B_OK || get_scheduler_mode() != other_mode(start))
		failures++;
	status = set_scheduler_mode(start);
	printf("root: set %d -> %s, mode now %d\n", (int)start, strerror(status),
		(int)get_scheduler_mode());
	if (status != B_OK || get_scheduler_mode() != start)
		failures++;

	status = set_scheduler_mode(7);
	printf("root: set 7 (invalid) -> %s\n", strerror(status));
	if (status != B_BAD_VALUE)
		failures++;

	child = fork();
	if (child == 0) {
		int bad = 0;
		if (setgid(1000) != 0 || setuid(1000) != 0) {
			perror("setuid");
			_exit(2);
		}
		printf("child: euid %d, get mode %d\n", (int)geteuid(),
			(int)get_scheduler_mode());
		status = set_scheduler_mode(other_mode(start));
		printf("child: set %d -> %s, mode now %d\n", (int)other_mode(start),
			strerror(status), (int)get_scheduler_mode());
		if (status != B_PERMISSION_DENIED || get_scheduler_mode() != start)
			bad = 1;
		_exit(bad);
	}
	waitpid(child, &childStatus, 0);
	if (!WIFEXITED(childStatus) || WEXITSTATUS(childStatus) != 0)
		failures++;

	if (get_scheduler_mode() != start)
		set_scheduler_mode(start);
	printf("RESULT: %s (mode %d)\n", failures == 0 ? "PASS" : "FAIL",
		(int)get_scheduler_mode());
	return failures != 0;
}
