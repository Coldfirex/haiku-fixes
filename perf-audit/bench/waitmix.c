/* waitmix: the stress-ng "wait" pattern, with every count reported.
 * A runner child pauses; a killer child loops kill(SIGSTOP), sched_yield(),
 * kill(SIGCONT) and counts its cycles; the parent loops
 * waitpid(runner, WUNTRACED | WCONTINUED) and counts stopped and continued
 * reports. stress-ng's bogo ops count only the continued reports.
 * usage: waitmix [seconds]
 */
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sched.h>
#include <unistd.h>
#include <sys/mman.h>
#include <sys/time.h>
#include <sys/wait.h>

static double
now(void)
{
	struct timeval tv;
	gettimeofday(&tv, NULL);
	return tv.tv_sec + tv.tv_usec / 1e6;
}

int
main(int argc, char** argv)
{
	int seconds = argc > 1 ? atoi(argv[1]) : 10;
	volatile long* cycles = mmap(NULL, 4096, PROT_READ | PROT_WRITE,
		MAP_SHARED | MAP_ANONYMOUS, -1, 0);
	long stopped = 0, continued = 0, other = 0, errors = 0;
	pid_t runner, killer;
	double end;

	if (cycles == MAP_FAILED)
		return 1;
	*cycles = 0;

	runner = fork();
	if (runner == 0) {
		for (;;)
			pause();
	}
	killer = fork();
	if (killer == 0) {
		for (;;) {
			kill(runner, SIGSTOP);
			sched_yield();
			kill(runner, SIGCONT);
			(*cycles)++;
		}
	}

	end = now() + seconds;
	while (now() < end) {
		int status;
		pid_t r = waitpid(runner, &status, WUNTRACED | WCONTINUED);
		if (r < 0) {
			errors++;
			continue;
		}
		if (WIFSTOPPED(status))
			stopped++;
		else if (WIFCONTINUED(status))
			continued++;
		else
			other++;
	}
	kill(killer, SIGKILL);
	kill(runner, SIGKILL);
	kill(runner, SIGCONT);
	waitpid(killer, NULL, 0);
	waitpid(runner, NULL, 0);

	printf("waitmix %d s: killer %ld stop/cont cycles (%.0f/s); waits: "
		"stopped %ld, continued %ld, other %ld, errors %ld, total %.0f/s\n",
		seconds, *cycles, *cycles / (double)seconds, stopped, continued,
		other, errors, (stopped + continued + other) / (double)seconds);
	return 0;
}
