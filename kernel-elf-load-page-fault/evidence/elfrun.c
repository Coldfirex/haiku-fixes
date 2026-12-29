/* elfrun load <program> [count]: starts the program with load_image() and tells how it ended.
   elfrun speed <a> <b> <blocks> <n>: starts a and b n times per block, order a b b a. */
#include <OS.h>
#include <image.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

extern char** environ;

static status_t
run(const char* path, status_t* result)
{
	const char* args[2];
	thread_id thread;
	args[0] = path;
	args[1] = NULL;
	*result = -1;
	thread = load_image(1, args, (const char**)environ);
	if (thread < 0)
		return thread;
	return wait_for_thread(thread, result);
}

int
main(int argc, char** argv)
{
	status_t status, result;
	int i, k, block;
	if (argc >= 3 && strcmp(argv[1], "load") == 0) {
		int count = argc > 3 ? atoi(argv[3]) : 1;
		for (i = 0; i < count; i++)
			status = run(argv[2], &result);
		printf("load: %s, result %ld\n", strerror(status), (long)result);
		return 0;
	}
	if (argc >= 6 && strcmp(argv[1], "speed") == 0) {
		int blocks = atoi(argv[4]), n = atoi(argv[5]);
		for (block = 0; block < blocks; block++) {
			bigtime_t time[2] = {0, 0};
			for (k = 0; k < 4; k++) {
				int which = (k == 1 || k == 2);
				bigtime_t start = system_time();
				for (i = 0; i < n; i++) {
					status = run(argv[2 + which], &result);
					if (status != B_OK || result != 0) {
						printf("speed: failed %s %ld\n", strerror(status), (long)result);
						return 1;
					}
				}
				time[which] += system_time() - start;
			}
			printf("speed block %d: old %.1f us, new %.1f us per start\n", block + 1,
				time[0] / (2.0 * n), time[1] / (2.0 * n));
			fflush(stdout);
		}
		return 0;
	}
	return 1;
}
