/*
 * sizerace: several programs change the size of one file at the same time.
 * Usage: sizerace race <file> <rounds> <seconds>
 *        sizerace append <file> <count> <bytes>
 * race: 6 programs append, grow, shrink, truncate and overwrite the file. After
 * each round all are killed with SIGKILL. The disk was filled with 'Z' before,
 * and no program writes a 'Z', so none may be in the file.
 */
#include <errno.h>
#include <fcntl.h>
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <sys/time.h>
#include <sys/wait.h>
#include <unistd.h>

static char buffer[1 << 20];

static double
now(void)
{
	struct timeval tv;
	gettimeofday(&tv, NULL);
	return tv.tv_sec + tv.tv_usec / 1e6;
}

static void
worker(const char* path, int number)
{
	struct stat st;
	int fd = open(path, O_RDWR);
	int append = open(path, O_WRONLY | O_APPEND);
	srand(getpid());
	memset(buffer, 'A' + number, sizeof(buffer));
	if (fd < 0 || append < 0)
		_exit(1);
	for (;;) {
		int size = 1 + rand() % 65536;
		fstat(fd, &st);
		switch (rand() % 8) {
			case 0:
				close(open(path, O_WRONLY | O_TRUNC));
				break;
			case 1:
				ftruncate(fd, st.st_size / 2);
				break;
			case 2:
			case 3:
				if (st.st_size < 1000 << 20)
					ftruncate(fd, st.st_size + (rand() % 256 << 20) + size);
				break;
			case 4:
				if (st.st_size < 1000 << 20) {
					pwrite(fd, buffer, size,
						st.st_size + (rand() % 128 << 20) + size);
				}
				break;
			case 5:
				pwrite(fd, buffer, size, st.st_size / 3);
				break;
			default:
				write(append, buffer, size);
		}
	}
}

int
main(int argc, char** argv)
{
	int fd, i, round, bad = 0;
	double start;
	if (argc != 5)
		return 2;
	fd = open(argv[2], O_RDWR | O_CREAT | O_TRUNC, 0644);
	if (fd < 0)
		return 1;
	if (strcmp(argv[1], "append") == 0) {
		close(fd);
		fd = open(argv[2], O_WRONLY | O_APPEND);
		start = now();
		for (i = 0; i < atoi(argv[3]); i++) {
			if (write(fd, buffer, atoi(argv[4])) != atoi(argv[4]))
				return 1;
		}
		printf("APPEND %s x %s bytes: %.3f s\n", argv[3], argv[4],
			now() - start);
		close(fd);
		unlink(argv[2]);
		return 0;
	}
	for (round = 0; round < atoi(argv[3]); round++) {
		pid_t pids[6];
		long long old = 0, total = 0;
		ssize_t bytes, k;
		int status, early = 0;
		for (i = 0; i < 6; i++) {
			pids[i] = fork();
			if (pids[i] == 0)
				worker(argv[2], i);
		}
		sleep(atoi(argv[4]));
		start = now();
		for (i = 0; i < 6; i++)
			kill(pids[i], SIGKILL);
		for (i = 0; i < 6; i++) {
			waitpid(pids[i], &status, 0);
			early += !WIFSIGNALED(status);
		}
		start = now() - start;
		lseek(fd, 0, SEEK_SET);
		while ((bytes = read(fd, buffer, sizeof(buffer))) > 0) {
			total += bytes;
			for (k = 0; k < bytes; k++)
				old += buffer[k] == 'Z';
		}
		if (old != 0 || early != 0)
			bad++;
		printf("RACE round %d: size %lld, old bytes %lld, ended early %d, "
			"killed after %.2f s\n", round, total, old, early, start);
		fflush(stdout);
	}
	close(fd);
	unlink(argv[2]);
	printf("RACE %s, %d of %s rounds bad\n", bad ? "FAILED" : "passed", bad,
		argv[3]);
	return bad != 0;
}
