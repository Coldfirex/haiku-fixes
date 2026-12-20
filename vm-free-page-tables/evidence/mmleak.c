/*
 * Copyright 2026, Alan Shearer.
 * mmleak <file> <variant> <rounds>: the stress-ng iomix rd_wr_mmap loop, in variants, measuring used pages before/after.
 * Each round maps 128 one-page mappings, writes them, optionally msyncs, then unmaps them all.
 * variants: 8 = 7 at the same fixed address every time (MAP_FIXED), 1 anon|shared with fd + msync random, 2 same without msync, 3 msync MS_SYNC, 4 msync MS_ASYNC,
 *           5 anon|shared fd -1 + msync random, 6 file shared (no MAP_ANONYMOUS) + msync random, 7 anon|private fd -1 + msync
 */
#include <fcntl.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/mman.h>
#include <unistd.h>
#include <OS.h>

static long long used(void) { system_info si; get_system_info(&si); return (long long)si.used_pages; }

int main(int argc, char **argv)
{
	if (argc < 4) { fprintf(stderr, "usage: mmleak <file> <variant 1-8> <rounds>\n"); return 2; }
	int v = atoi(argv[2]), rounds = atoi(argv[3]);
	long ps = sysconf(_SC_PAGESIZE);
	off_t size = 64LL * 1024 * 1024;
	int fd = open(argv[1], O_RDWR | O_CREAT, 0644);
	if (fd < 0 || ftruncate(fd, size) != 0) { perror("open/ftruncate"); return 1; }
	long long u0 = used();
	int failed = 0, synced = 0;
	for (int r = 0; r < rounds; r++) {
		void *m[128];
		for (int i = 0; i < 128; i++) {
			off_t posn = ((off_t)(random() % (size / ps))) * ps;
			int flags = MAP_SHARED, mfd = fd;
			if (v <= 5 || v == 7) flags |= MAP_ANONYMOUS;
			if (v == 5 || v == 7) mfd = -1;
			if (v == 7 || v == 8) { flags = MAP_PRIVATE | MAP_ANONYMOUS; mfd = -1; }
			if (v == 8) { static char *b8; if (!b8) { b8 = mmap(NULL, 128 * ps, PROT_READ | PROT_WRITE, MAP_PRIVATE | MAP_ANONYMOUS, -1, 0); munmap(b8, 128 * ps); } m[i] = mmap(b8 + i * ps, ps, PROT_READ | PROT_WRITE, flags | MAP_FIXED, -1, 0); } else
			m[i] = mmap(NULL, ps, PROT_READ | PROT_WRITE, flags, mfd, v == 6 ? posn : (mfd < 0 ? 0 : posn));
			if (m[i] == MAP_FAILED) failed++;
		}
		for (int i = 0; i < 128; i++) {
			if (m[i] == MAP_FAILED) continue;
			volatile unsigned char c = ((unsigned char *)m[i])[0]; (void)c;
			memset(m[i], random() & 0xff, ps);
			int how = -1;
			if (v == 1 || v == 5 || v == 6 || v == 7 || v == 8) how = (random() & 1) ? MS_ASYNC : MS_SYNC;
			if (v == 3) how = MS_SYNC;
			if (v == 4) how = MS_ASYNC;
			if (how != -1 && msync(m[i], ps, how) == 0) synced++;
		}
		for (int i = 0; i < 128; i++)
			if (m[i] != MAP_FAILED) munmap(m[i], ps);
	}
	long long u1 = used();
	printf("variant %d: %d rounds x 128 maps, mmap failed %d, msync ok %d, used pages %lld -> %lld (%+lld = %+lld MB)\n",
		v, rounds, failed, synced, u0, u1, u1 - u0, (u1 - u0) * ps / 1048576);
	close(fd);
	return 0;
}
