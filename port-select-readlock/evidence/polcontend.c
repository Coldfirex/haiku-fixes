/* polcontend: N reader threads pread() 1 byte of /dev/zero in a loop while
 * one thread poll()s (or select()s) many idle pipe descriptors with a zero
 * timeout. Prints reads/s of all readers and polls/s, so the cost of the
 * descriptor table lock taken by select_fd()/deselect_fd() shows up in the
 * readers' rate.
 * usage: polcontend [seconds] [readers] [pipes] [none|poll|select]
 */
#include <OS.h>
#include <fcntl.h>
#include <poll.h>
#include <pthread.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/select.h>
#include <unistd.h>

static volatile int sStop;
static int sZero;

static void* reader(void* arg)
{
	long* count = (long*)arg;
	char c;
	while (!sStop) {
		if (pread(sZero, &c, 1, 0) == 1)
			(*count)++;
	}
	return NULL;
}

int main(int argc, char** argv)
{
	int seconds = argc > 1 ? atoi(argv[1]) : 5;
	int readers = argc > 2 ? atoi(argv[2]) : 4;
	int pipes = argc > 3 ? atoi(argv[3]) : 64;
	const char* mode = argc > 4 ? argv[4] : "poll";
	sZero = open("/dev/zero", O_RDONLY);
	if (sZero < 0) { perror("open /dev/zero"); return 1; }

	struct pollfd* pfds = calloc(pipes, sizeof(struct pollfd));
	int maxfd = 0;
	for (int i = 0; i < pipes; i++) {
		int p[2];
		if (pipe(p) != 0) { perror("pipe"); return 1; }
		pfds[i].fd = p[0];
		pfds[i].events = POLLIN;
		if (p[0] > maxfd) maxfd = p[0];
	}

	pthread_t* threads = calloc(readers, sizeof(pthread_t));
	long* counts = calloc(readers, sizeof(long));
	for (int i = 0; i < readers; i++)
		pthread_create(&threads[i], NULL, reader, &counts[i]);

	long polls = 0;
	bigtime_t end = system_time() + seconds * 1000000LL;
	if (strcmp(mode, "poll") == 0) {
		while (system_time() < end) {
			poll(pfds, pipes, 0);
			polls++;
		}
	} else if (strcmp(mode, "select") == 0) {
		while (system_time() < end) {
			fd_set set;
			FD_ZERO(&set);
			for (int i = 0; i < pipes; i++)
				FD_SET(pfds[i].fd, &set);
			struct timeval tv = { 0, 0 };
			select(maxfd + 1, &set, NULL, NULL, &tv);
			polls++;
		}
	} else
		snooze_until(end, B_SYSTEM_TIMEBASE);

	sStop = 1;
	long reads = 0;
	for (int i = 0; i < readers; i++) {
		pthread_join(threads[i], NULL);
		reads += counts[i];
	}
	printf("%-6s readers %d pipes %d: %.2f M reads/s, %.0f %ss/s\n", mode,
		readers, pipes, reads / (double)seconds / 1e6, polls / (double)seconds,
		strcmp(mode, "none") == 0 ? "poll" : mode);
	return 0;
}
