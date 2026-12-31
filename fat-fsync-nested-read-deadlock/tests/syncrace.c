/* syncrace DIR SECONDS WORKERS   several programs write and fsync the same four
   files and are killed at random. Files are never cut. Prints a line every 10 s,
   so a hang shows as silence. Afterwards each byte must be 0 or a worker's mark.
   C89, for gcc2. */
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
		int fd, n = 1 + rand() % (int)sizeof(buf);
		long at = (long)(((double)rand() / RAND_MAX) * (MAXSIZE - n));
		sprintf(p, "%s/sync%d", dir, rand() % FILES);
		fd = open(p, O_RDWR | O_CREAT, 0644);
		if (fd < 0) {
			usleep(5000);
			continue;
		}
		if (rand() % 100 < 60)
			pwrite(fd, buf, n, at);
		else
			fsync(fd);
		close(fd);
	}
}
int main(int argc, char** argv)
{
	pid_t pid[16];
	time_t end, start, shown = 0;
	int i, w, st, seed = 1, bad = 0;
	long kills = 0;
	if (argc < 4)
		return 2;
	w = atoi(argv[3]);
	start = time(NULL);
	end = start + atoi(argv[2]);
	for (i = 0; i < w; i++) {
		pid[i] = fork();
		if (pid[i] == 0)
			child(argv[1], i + 1, seed);
		seed++;
	}
	while (time(NULL) < end) {
		usleep(100000 + rand() % 400000);
		i = rand() % w;
		kill(pid[i], SIGKILL);
		waitpid(pid[i], &st, 0);
		kills++;
		if (time(NULL) - shown >= 10) {
			shown = time(NULL);
			printf("%ld s, %ld kills\n", (long)(shown - start), kills);
			fflush(stdout);
		}
		pid[i] = fork();
		if (pid[i] == 0)
			child(argv[1], i + 1, seed);
		seed++;
	}
	for (i = 0; i < w; i++) {
		kill(pid[i], SIGKILL);
		waitpid(pid[i], &st, 0);
	}
	printf("syncrace: %ld kills\n", kills);
	for (i = 0; i < FILES; i++) {
		char p[400];
		struct stat s;
		long at = 0, got, k, other = 0;
		int fd;
		sprintf(p, "%s/sync%d", argv[1], i);
		fd = open(p, O_RDONLY);
		if (fd < 0 || fstat(fd, &s) != 0) {
			printf("sync%d: cannot open\n", i);
			bad++;
			continue;
		}
		while ((got = read(fd, buf, sizeof(buf))) > 0) {
			for (k = 0; k < got; k++) {
				unsigned char c = (unsigned char)buf[k];
				if (c != 0 && !(c > 0xa0 && c <= 0xa0 + w))
					other++;
			}
			at += got;
		}
		close(fd);
		printf("sync%d: size %ld read %ld wrong %ld\n", i, (long)s.st_size, at, other);
		if (other || at != (long)s.st_size)
			bad++;
	}
	printf("syncrace: %s\n", bad ? "BAD" : "good");
	return bad != 0;
}
