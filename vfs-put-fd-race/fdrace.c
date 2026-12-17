/* fdrace close|dup|poll|poll <mount point> [writers]: use an open file around a forced unmount of its volume (scratch disk only!).
 * close: threads write to one descriptor, the volume is unmounted by force, and the descriptor is closed shortly after it was
 *        disconnected. To hit the window reliably, the kernel needs the delay of delay.diff.
 * dup:   threads call dup() and close() on the descriptor all the time, like dd, which opens its output, calls dup2() and closes the
 *        first descriptor. Better with the delay, too.
 * poll:  a thread waits in poll() on the file during the forced unmount, then the descriptor is closed. Needs no delay.
 * gcc -o fdrace fdrace.c -lbe */
#include <errno.h>
#include <fcntl.h>
#include <poll.h>
#include <pthread.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include <OS.h>
#include <fs_volume.h>

static int sFD;
static const char* sMount;

static void* writer(void* arg)
{
	size_t size = 8 * 1024 * 1024;
	char* buffer = malloc(size);
	long count = 0;
	memset(buffer, (int)(long)arg, size);
	while (pwrite(sFD, buffer, size, (long)arg * size) >= 0)
		count++;
	printf("writer %ld: %ld writes, then %s\n", (long)arg, count, strerror(errno));
	free(buffer);
	return NULL;
}

static void* duper(void* arg)
{
	long count = 0;
	int fd;
	while ((fd = dup(sFD)) >= 0) {
		close(fd);
		count++;
	}
	printf("dup %ld: %ld times, then %s\n", (long)arg, count, strerror(errno));
	return NULL;
}

static void* poller(void* arg)
{
	struct pollfd p = { sFD, 0, 0 };
	int result = poll(&p, 1, 4000);
	printf("poll: %d, revents %x\n", result, p.revents);
	return NULL;
}

static void* unmounter(void* arg)
{
	status_t status;
	snooze(500000);
	status = fs_unmount_volume(sMount, B_FORCE_UNMOUNT);
	printf("unmount: %s\n", strerror(status));
	return NULL;
}

int main(int argc, char** argv)
{
	char path[1024];
	pthread_t threads[16], unmountThread;
	int i, isPoll, isDup, count;
	if (argc < 3)
		return 2;
	isPoll = strcmp(argv[1], "poll") == 0;
	isDup = strcmp(argv[1], "dup") == 0;
	sMount = argv[2];
	count = isPoll ? 1 : argc > 3 ? atoi(argv[3]) : 4;
	if (count < 1 || count > 16)
		return 2;
	setvbuf(stdout, NULL, _IOLBF, 0);
	snprintf(path, sizeof(path), "%s/fdrace", sMount);
	sFD = open(path, O_RDWR | O_CREAT, 0644);
	if (sFD < 0) {
		perror("open");
		return 1;
	}
	for (i = 0; i < count; i++)
		pthread_create(&threads[i], NULL, isPoll ? poller : isDup ? duper : writer, (void*)(long)i);
	pthread_create(&unmountThread, NULL, unmounter, NULL);
	if (isPoll)
		pthread_join(threads[0], NULL);
	else {
		while (fcntl(sFD, F_GETFL) >= 0)
			snooze(1000);
		snooze(100000);
	}
	i = close(sFD);
	printf("close: %s\n", i == 0 ? "ok" : strerror(errno));
	pthread_join(unmountThread, NULL);
	if (!isPoll) {
		for (i = 0; i < count; i++)
			pthread_join(threads[i], NULL);
	}
	printf("FDRACE-DONE\n");
	return 0;
}
