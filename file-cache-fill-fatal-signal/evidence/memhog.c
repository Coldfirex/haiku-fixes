/* memhog FREE_MB SECONDS [SWAP_MB]: takes memory until only FREE_MB are free or cached, keeps it at that level, and reports the lowest value. */
#include <OS.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/mman.h>

static int64 available(void) { system_info i; get_system_info(&i); return ((int64)i.max_pages - i.used_pages) / 256; }

int main(int argc, char** argv)
{
	int64 target = atoi(argv[1]), low = 1 << 30, got = 0; int refused = 0; bigtime_t end = system_time() + atoi(argv[2]) * 1000000LL;
	int64 cap = available() + (argc > 3 ? atoi(argv[3]) : 250);	/* this much goes to swap at most, or nothing else runs any more */
	while (system_time() < end) {
		int64 a = available(); if (a < low) low = a;
		if (a > target && got < cap) {
			void* p = mmap(NULL, 1 << 20, PROT_READ | PROT_WRITE, MAP_PRIVATE | MAP_ANON, -1, 0);
			if (p == MAP_FAILED) { refused++; snooze(100000); continue; }
			memset(p, 0x5a, 1 << 20); got++;
		} else snooze(100000);
	}
	printf("memhog: lowest free MB %lld, took %lld MB, refused %d times\n", (long long)low, (long long)got, refused);
	return 0;
}
