/* jailmode: a jailed team may not change the scheduler mode, as root or not. */
#include <OS.h>
#include <scheduler.h>
#include <stdio.h>
#include <string.h>
#include <sys/wait.h>
#include <unistd.h>
extern status_t my_enter_jail(void);

static int
run(uid_t uid)
{
	int32 start = get_scheduler_mode();
	int32 other = start == SCHEDULER_MODE_LOW_LATENCY
		? SCHEDULER_MODE_POWER_SAVING : SCHEDULER_MODE_LOW_LATENCY;
	int childStatus;
	pid_t child = fork();
	if (child == 0) {
		status_t jail = my_enter_jail();
		status_t status;
		if (uid != 0 && (setgid(uid) != 0 || setuid(uid) != 0))
			_exit(2);
		status = set_scheduler_mode(other);
		printf("jailed euid %d: jail %s, set %d -> %s, mode now %d\n",
			(int)geteuid(), strerror(jail), (int)other, strerror(status),
			(int)get_scheduler_mode());
		_exit(jail != B_OK || status != B_NOT_ALLOWED
			|| get_scheduler_mode() != start);
	}
	waitpid(child, &childStatus, 0);
	if (get_scheduler_mode() != start)
		set_scheduler_mode(start);
	return !WIFEXITED(childStatus) || WEXITSTATUS(childStatus) != 0;
}

int
main(void)
{
	int failures;
	setvbuf(stdout, NULL, _IONBF, 0);
	failures = run(0);
	failures += run(1000);
	printf("JAILMODE: %s\n", failures == 0 ? "PASS" : "FAIL");
	return failures != 0;
}
