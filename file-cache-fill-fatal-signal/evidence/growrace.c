/* growrace DIR SECONDS WORKERS   several programs grow, cut and write the same
   four files, and are killed at random. Before the run the volume was filled
   with 0x55 and emptied. When all have ended, each byte of the files must be 0
   or a worker's mark: 0x55 is data of a deleted file. C89, for gcc2. */
#include <errno.h>
#include <fcntl.h>
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <sys/types.h>
#include <sys/wait.h>
#include <time.h>
#include <unistd.h>
#define FILES 4
#define MAXSIZE (48L * 1048576)
static char buf[262144];
static void child(const char* dir, int w, int seed)
{
	char p[400];
	srand(seed);
	memset(buf, 0xa0 + w, sizeof(buf));
	for (;;) {
		int fd, r = rand() % 100, n = 1 + rand() % (int)sizeof(buf);
		long at = (long)(((double)rand() / RAND_MAX) * (MAXSIZE - n));
		sprintf(p, "%s/race%d", dir, rand() % FILES);
		fd = open(p, O_RDWR | O_CREAT | (r < 5 ? O_TRUNC : 0), 0644);
		if (fd < 0) {
			usleep(5000);
			continue;
		}
		if (r < 55)
			pwrite(fd, buf, n, at);
		else if (r < 80)
			ftruncate(fd, at);
		else if (r < 90)
			ftruncate(fd, rand() % 100000);
		else
			fsync(fd);
		close(fd);
	}
}
int main(int argc, char** argv)
{
	pid_t pid[16];
	time_t end;
	int i, w, st, seed = 1, bad = 0;
	long kills = 0, slow = 0;
	if (argc < 4)
		return 2;
	w = atoi(argv[3]);
	end = time(NULL) + atoi(argv[2]);
	for (i = 0; i < w; i++) {
		pid[i] = fork();
		if (pid[i] == 0)
			child(argv[1], i + 1, seed);
		seed++;
	}
	while (time(NULL) < end) {
		time_t t = time(NULL);
		usleep(100000 + rand() % 400000);
		i = rand() % w;
		kill(pid[i], SIGKILL);
		waitpid(pid[i], &st, 0);
		if (time(NULL) - t > slow)
			slow = time(NULL) - t;
		kills++;
		pid[i] = fork();
		if (pid[i] == 0)
			child(argv[1], i + 1, seed);
		seed++;
	}
	for (i = 0; i < w; i++) {
		kill(pid[i], SIGKILL);
		waitpid(pid[i], &st, 0);
	}
	printf("growrace: %ld kills, longest wait for one %ld s\n", kills, slow);
	for (i = 0; i < FILES; i++) {
		char p[400];
		struct stat s;
		long at = 0, got, k, old = 0, marks = 0, other = 0, zero = 0;
		int fd;
		sprintf(p, "%s/race%d", argv[1], i);
		fd = open(p, O_RDONLY);
		if (fd < 0 || fstat(fd, &s) != 0) {
			printf("race%d: open: %s\n", i, strerror(errno));
			continue;
		}
		while ((got = read(fd, buf, sizeof(buf))) > 0) {
			for (k = 0; k < got; k++) {
				unsigned char c = (unsigned char)buf[k];
				if (c == 0) zero++;
				else if (c == 0x55) old++;
				else if (c > 0xa0 && c <= 0xa0 + w) marks++;
				else other++;
			}
			at += got;
		}
		close(fd);
		printf("race%d: size %ld read %ld zero %ld marks %ld OLD %ld other %ld\n",
			i, (long)s.st_size, at, zero, marks, old, other);
		if (old || other || at != (long)s.st_size)
			bad++;
	}
	printf("growrace: %s\n", bad ? "BAD" : "good");
	return bad != 0;
}
