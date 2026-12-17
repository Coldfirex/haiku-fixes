/* shortread <file> <seconds>: one process shortens a file and fills it again, others read it. A read() that reports bytes it did not store leaves the
   marker 0xAA in the buffer. Run with memory low (hogs.c), so that reads of 64 KiB and more go past the file cache. Exit 1 if any were found. */
#include <fcntl.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/wait.h>
#include <time.h>
#include <unistd.h>
enum { SIZE = 4 << 20, CHUNK = 1 << 20 };
int main(int c, char** v)
{
	time_t end = time(NULL) + atoi(v[2]); int i, st, bad = 0; pid_t p[4], w; int fd = open(v[1], O_RDWR | O_CREAT | O_TRUNC, 0644);
	char* b = malloc(SIZE); memset(b, 0x55, SIZE); if (fd < 0 || pwrite(fd, b, SIZE, 0) != SIZE) { perror("setup"); return 2; } fsync(fd);
	if ((w = fork()) == 0) { unsigned s = 1; long n = 0; while (time(NULL) < end) { off_t to = (rand_r(&s) % (SIZE / 512)) * 512 + rand_r(&s) % 512;
		if (ftruncate(fd, to) != 0) perror("ftruncate"); usleep(rand_r(&s) % 3000); if (pwrite(fd, b + to, SIZE - to, to) < 0) perror("pwrite"); fsync(fd); n++; }
		printf("cuts: %ld\n", n); fflush(stdout); _exit(0); }
	for (i = 0; i < 4; i++) if ((p[i] = fork()) == 0) { unsigned s = i + 10; long n = 0, shortr = 0, wrong = 0, err = 0; unsigned char* r = malloc(CHUNK); ssize_t g, k;
		while (time(NULL) < end) { off_t o = rand_r(&s) % (SIZE - CHUNK); memset(r, 0xAA, CHUNK); g = pread(fd, r, CHUNK, o); n++;
			if (g < 0) { err++; continue; } if (g < CHUNK) shortr++;
			for (k = 0; k < g && r[k] != 0xAA; k++); if (k < g) { if (wrong++ < 3) { printf("read at %lld returned %ld, not stored from %ld\n", (long long)o, (long)g, (long)k); fflush(stdout); } } }
		printf("reader %d: %ld reads, %ld short, %ld errors, %ld WRONG\n", i, n, shortr, err, wrong); fflush(stdout); _exit(wrong != 0); }
	for (i = 0; i < 4; i++) { waitpid(p[i], &st, 0); if (st != 0) bad = 1; } waitpid(w, &st, 0); printf(bad ? "RESULT: BAD\n" : "RESULT: ok\n"); return bad;
}
