/* cutsync DIR SECONDS   one program writes the first MB of a file, one cuts the
   file to 0, two call fsync(). Counts what fsync() returns: on a good disk it must
   not fail. No write ever starts behind the end of the file. C89, for gcc2. */
#include <errno.h>
#include <fcntl.h>
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/types.h>
#include <sys/wait.h>
#include <time.h>
#include <unistd.h>
static char buf[1048576];
int main(int argc, char** argv)
{
	char p[400];
	pid_t pid[3];
	time_t end, shown, start;
	long calls = 0, bad = 0;
	int i, st, fd, first = 0;
	if (argc < 3)
		return 2;
	sprintf(p, "%s/cut", argv[1]);
	fd = open(p, O_RDWR | O_CREAT, 0644);
	if (fd < 0) {
		perror("open");
		return 2;
	}
	start = shown = time(NULL);
	end = start + atoi(argv[2]);
	for (i = 0; i < 3; i++) {
		pid[i] = fork();
		if (pid[i] != 0)
			continue;
		memset(buf, 0xa1, sizeof(buf));
		srand(i + 1);
		for (;;) {
			if (i == 0)
				pwrite(fd, buf, sizeof(buf), 0);
			else if (i == 1) {
				ftruncate(fd, 0);
				usleep(rand() % 20000);
			} else
				fsync(fd);
		}
	}
	while (time(NULL) < end) {
		calls++;
		if (fsync(fd) != 0) {
			if (bad++ == 0)
				first = errno;
		}
		if (time(NULL) - shown >= 10) {
			shown = time(NULL);
			printf("%ld s, %ld fsync calls, %ld failed\n", (long)(shown - start), calls, bad);
			fflush(stdout);
		}
	}
	for (i = 0; i < 3; i++) {
		kill(pid[i], SIGKILL);
		waitpid(pid[i], &st, 0);
	}
	printf("cutsync: %ld fsync calls, %ld failed, first error: %s\n", calls, bad, bad ? strerror(first) : "none");
	printf("cutsync: %s\n", bad ? "BAD" : "good");
	return bad != 0;
}
