/*
 * tlbstale: does a CPU keep using a page that another team unmapped?
 *
 * Team A (parent) maps a file MAP_SHARED and runs a thread that keeps reading
 * its pages (never switching address space). Team B (child) truncates the
 * file, which unmaps and frees the pages from B's context, then fills fresh
 * memory with 0xEE so freed pages get reused.
 *
 * Correct: after the truncate, A's reads fault (SIGSEGV/SIGBUS) or see a new
 * page (zeros). Stale TLB: A keeps reading 'A' from the freed page, or B's
 * 0xEE once the page is reused. Read-only; never writes to the mapping.
 * Usage: tlbstale [pages] [fill MiB] [rounds]
 */
#include <OS.h>
#include <errno.h>
#include <fcntl.h>
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/mman.h>
#include <sys/wait.h>
#include <unistd.h>

#define PG 4096

static volatile unsigned char* sMap;
static int sPages;
static volatile int sTruncated, sStop, sFaulted;
static volatile bigtime_t sTruncTime, sLastA, sFirstEE, sFaultTime;
static volatile long long sReadsAfter;

static void
fault_handler(int sig)
{
	sFaultTime = system_time();
	sFaulted = sig;
	sStop = 1;
	/* don't return into the faulting load */
	for (;;)
		snooze(1000000);
}

static status_t
reader(void* arg)
{
	while (!sStop) {
		for (int i = 0; i < sPages && !sStop; i++) {
			unsigned char c = sMap[(size_t)i * PG + 123];
			if (sTruncated) {
				sReadsAfter++;
				if (c == 'A')
					sLastA = system_time();
				else if (c == 0xEE && sFirstEE == 0)
					sFirstEE = system_time();
			}
		}
	}
	return 0;
}

static int
one_round(const char* path, int fillMiB)
{
	int fd = open(path, O_RDWR | O_CREAT | O_TRUNC, 0644);
	if (fd < 0) { perror("open"); return 1; }
	char buf[PG];
	memset(buf, 'A', sizeof(buf));
	for (int i = 0; i < sPages; i++)
		if (write(fd, buf, PG) != PG) { perror("write"); return 1; }
	fsync(fd);

	sMap = mmap(NULL, (size_t)sPages * PG, PROT_READ, MAP_SHARED, fd, 0);
	if (sMap == MAP_FAILED) { perror("mmap"); return 1; }
	sTruncated = sStop = sFaulted = 0;
	sTruncTime = sLastA = sFirstEE = sFaultTime = 0;
	sReadsAfter = 0;

	thread_id t = spawn_thread(reader, "tlb reader", 15, NULL);
	resume_thread(t);
	snooze(200000);		/* reader has touched every page */

	int toChild[2], fromChild[2];
	pipe(toChild); pipe(fromChild);
	pid_t pid = fork();
	if (pid == 0) {
		char c;
		read(toChild[0], &c, 1);
		bigtime_t t0 = system_time();
		if (ftruncate(fd, 0) != 0) _exit(2);
		write(fromChild[1], &t0, sizeof(t0));
		/* reuse freed pages */
		size_t size = (size_t)fillMiB << 20;
		unsigned char* p = malloc(size);
		if (p != NULL) memset(p, 0xEE, size);
		snooze(500000);
		_exit(0);
	}
	write(toChild[1], "g", 1);
	bigtime_t t0;
	read(fromChild[0], &t0, sizeof(t0));
	sTruncTime = system_time();
	sTruncated = 1;
	snooze(1500000);
	sStop = 1;
	int st;
	waitpid(pid, &st, 0);
	if (!sFaulted) {
		status_t r;
		wait_for_thread(t, &r);
	}

	if (sFaulted)
		printf("  fault (signal %d) %lld us after truncate, %lld reads after"
			" -> OK\n", sFaulted, (long long)(sFaultTime - sTruncTime),
			sReadsAfter);
	else if (sLastA > sTruncTime + 100000 || sFirstEE != 0) {
		printf("  STALE: still read 'A' %lld us after truncate, %lld reads\n",
			(long long)(sLastA - sTruncTime), sReadsAfter);
		if (sFirstEE != 0)
			printf("    read the other team's 0xEE %lld us after truncate\n",
				(long long)(sFirstEE - sTruncTime));
	} else
		printf("  no 'A' after %lld us, no fault, %lld reads -> OK (new pages)\n",
			sLastA ? (long long)(sLastA - sTruncTime) : 0LL, sReadsAfter);
	close(fd);
	return sFaulted ? 2 : 0;
}

int
main(int argc, char** argv)
{
	sPages = argc > 1 ? atoi(argv[1]) : 64;
	int fillMiB = argc > 2 ? atoi(argv[2]) : 256;
	int rounds = argc > 3 ? atoi(argv[3]) : 5;
	signal(SIGSEGV, fault_handler);
	signal(SIGBUS, fault_handler);
	printf("tlbstale: %d pages, fill %d MiB, %d rounds\n", sPages, fillMiB,
		rounds);
	for (int r = 0; r < rounds; r++) {
		char path[64];
		snprintf(path, sizeof(path), "/boot/home/smp/tlbstale.%d", r);
		if (one_round(path, fillMiB) == 2) {
			printf("RESULT: done (faulted)\n");
			return 0;
		}
		unlink(path);
	}
	printf("RESULT: done\n");
	return 0;
}
