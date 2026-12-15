/*
 * Raw disk I/O that nvme_disk must bounce (buffer not 4 byte aligned), in several
 * parts, with a bad sector in the first, a later or no part. Each case runs in its own
 * process; one that is not back after 20 s is reported as HANG.
 * bouncefail <raw device> <bad write offset> <bad read offset>
 */
#include <errno.h>
#include <fcntl.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/wait.h>
#include <unistd.h>

#define LEN (4 * 1024 * 1024)

static const char* sDevice;

static int
run(const char* name, int isWrite, off_t offset, int misalign, int expectError)
{
	int fds[2];
	pipe(fds);
	fflush(stdout);
	pid_t pid = fork();
	if (pid == 0) {
		char* buffer;
		posix_memalign((void**)&buffer, 4096, LEN + 4096);
		memset(buffer, 0x5a, LEN + 4096);
		int fd = open(sDevice, O_RDWR);
		errno = 0;
		ssize_t r = isWrite ? pwrite(fd, buffer + misalign, LEN, offset)
			: pread(fd, buffer + misalign, LEN, offset);
		int result[2] = { (int)r, r < 0 ? errno : 0 };
		write(fds[1], result, sizeof(result));
		_exit(0);
	}
	close(fds[1]);
	int i, done = 0, status;
	for (i = 0; i < 200 && !done; i++) {
		usleep(100000);
		done = waitpid(pid, &status, WNOHANG) == pid;
	}
	if (!done) {
		printf("%-28s HANG (pid %d)\n", name, (int)pid);
		close(fds[0]);
		return 1;
	}
	int result[2] = { -2, 0 };
	read(fds[0], result, sizeof(result));
	close(fds[0]);
	int ok = expectError ? result[0] < LEN : result[0] == LEN;
	printf("%-28s returned %d (%s) after %d ms: %s\n", name, result[0],
		result[0] < 0 ? strerror(result[1]) : "-", i * 100, ok ? "ok" : "WRONG");
	return !ok;
}

int
main(int argc, char** argv)
{
	sDevice = argv[1];
	off_t w = strtoll(argv[2], NULL, 0), r = strtoll(argv[3], NULL, 0);
	off_t mb = 1024 * 1024;
	int bad = 0;
	bad += run("write aligned good", 1, w + 16 * mb, 0, 0);
	bad += run("write bounced good", 1, w + 16 * mb, 1, 0);
	bad += run("read bounced good", 0, r + 16 * mb, 1, 0);
	bad += run("write aligned bad later", 1, w - 2 * mb, 0, 1);
	bad += run("write bounced bad first", 1, w, 1, 1);
	bad += run("read bounced bad first", 0, r, 1, 1);
	bad += run("write bounced bad later", 1, w - 2 * mb, 1, 1);
	bad += run("read bounced bad later", 0, r - 2 * mb, 1, 1);
	printf("BOUNCE-END bad=%d\n", bad);
	return bad != 0;
}
