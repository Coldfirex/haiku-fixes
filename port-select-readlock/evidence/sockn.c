/*
 * sockn.c: test helper (not for submission). Tells a stress-ng sockpair
 * "read error detected" false alarm from real AF_UNIX stream damage.
 *
 * sockn <pairs> <seconds>
 *
 * Like stress-sockpair: a writer process sends 4096-byte blocks whose first
 * byte is the 8-bit sum of the other bytes, a reader does read(fd, buf, 4096)
 * on each pair in turn. On top of stress-ng's per-read checksum, the reader
 * keeps the stream offset of each pair and checks every byte against what was
 * written, so it does not care where reads start or end. The writer finishes
 * partial writes (and counts them), so the expected stream is exact.
 *
 * Output: reads, short reads, per-read checksum failures (split by n == 4096
 * or not), partial writes, and stream byte mismatches. Checksum failures with
 * zero mismatches = the test's assumption; any mismatch = real data damage.
 */
#include <errno.h>
#include <signal.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/socket.h>
#include <sys/wait.h>
#include <time.h>
#include <unistd.h>

#define SZ 4096
#define MAXP 32

/* byte at stream offset off of a pair: block k = off / SZ, j = off % SZ */
static uint8_t
expected(uint64_t off)
{
	uint64_t k = off / SZ;
	unsigned j = off % SZ;
	uint8_t v = (uint8_t)k, sum = 0;
	unsigned i;

	if (j != 0)
		return (uint8_t)(v + j - 1);
	for (i = 1; i < SZ; i++)
		sum += (uint8_t)(v + i - 1);
	return sum;
}

static void
fill(uint8_t *buf, uint64_t k)
{
	uint8_t v = (uint8_t)k, sum = 0;
	unsigned i;

	for (i = 1; i < SZ; i++) {
		buf[i] = (uint8_t)(v + i - 1);
		sum += buf[i];
	}
	buf[0] = sum;
}

static int
memchk(const uint8_t *buf, size_t n)
{
	uint8_t sum = 0;
	size_t i;

	for (i = 1; i < n; i++)
		sum += buf[i];
	return sum != buf[0];
}

int
main(int argc, char **argv)
{
	int pairs = argc > 1 ? atoi(argv[1]) : 8;
	int secs = argc > 2 ? atoi(argv[2]) : 60;
	int fds[MAXP][2];
	pid_t pid;
	int i;

	if (pairs < 1 || pairs > MAXP)
		return 2;
	for (i = 0; i < pairs; i++) {
		if (socketpair(AF_UNIX, SOCK_STREAM, 0, fds[i]) < 0) {
			perror("socketpair");
			return 2;
		}
	}

	pid = fork();
	if (pid < 0)
		return 2;
	if (pid == 0) {
		/* reader */
		uint64_t off[MAXP] = { 0 };
		uint64_t reads = 0, shortr = 0, fail_full = 0, fail_short = 0;
		uint64_t mism = 0, logged = 0;
		uint8_t buf[SZ];
		int live = pairs;

		for (i = 0; i < pairs; i++)
			close(fds[i][1]);
		while (live > 0) {
			live = 0;
			for (i = 0; i < pairs; i++) {
				ssize_t n, b;

				if (fds[i][0] < 0)
					continue;
				live++;
				n = read(fds[i][0], buf, SZ);
				if (n == 0) {
					close(fds[i][0]);
					fds[i][0] = -1;
					continue;
				}
				if (n < 0) {
					if (errno == EINTR || errno == EAGAIN)
						continue;
					printf("read error %s\n", strerror(errno));
					close(fds[i][0]);
					fds[i][0] = -1;
					continue;
				}
				reads++;
				if (n < SZ)
					shortr++;
				if (memchk(buf, n)) {
					if (n == SZ)
						fail_full++;
					else
						fail_short++;
					if (logged++ < 10) {
						printf("checksum fail: pair %d n %zd stream "
							"offset %llu (block offset %llu)\n", i, n,
							(unsigned long long)off[i],
							(unsigned long long)(off[i] % SZ));
					}
				}
				for (b = 0; b < n; b++) {
					if (buf[b] != expected(off[i] + b)) {
						if (mism++ < 10) {
							printf("MISMATCH: pair %d offset %llu got "
								"%u want %u (read n %zd)\n", i,
								(unsigned long long)(off[i] + b), buf[b],
								expected(off[i] + b), n);
						}
					}
				}
				off[i] += n;
			}
		}
		printf("reader: reads %llu short %llu checksum-fail n==4096 %llu "
			"n<4096 %llu stream-mismatch-bytes %llu\n",
			(unsigned long long)reads, (unsigned long long)shortr,
			(unsigned long long)fail_full, (unsigned long long)fail_short,
			(unsigned long long)mism);
		fflush(stdout);
		_exit(mism ? 1 : 0);
	} else {
		/* writer */
		uint64_t blocks[MAXP] = { 0 }, partial = 0, total = 0;
		uint8_t buf[SZ];
		time_t end = time(NULL) + secs;
		int status;

		for (i = 0; i < pairs; i++)
			close(fds[i][0]);
		while (time(NULL) < end) {
			for (i = 0; i < pairs; i++) {
				size_t done = 0;

				fill(buf, blocks[i]);
				while (done < SZ) {
					ssize_t w = write(fds[i][1], buf + done, SZ - done);
					if (w < 0) {
						if (errno == EINTR || errno == EAGAIN)
							continue;
						printf("write error %s\n", strerror(errno));
						return 2;
					}
					if (done == 0 && w < SZ)
						partial++;
					done += w;
				}
				blocks[i]++;
				total++;
			}
		}
		for (i = 0; i < pairs; i++)
			close(fds[i][1]);
		waitpid(pid, &status, 0);
		printf("writer: blocks %llu partial writes %llu\n",
			(unsigned long long)total, (unsigned long long)partial);
		return WIFEXITED(status) ? WEXITSTATUS(status) : 3;
	}
}
