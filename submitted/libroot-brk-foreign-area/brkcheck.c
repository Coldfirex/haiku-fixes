/* brkcheck.c: the stress-ng brk sequence (7 x sbrk(+page) with a check word at the top, brk(same), sbrk(-page) + brk(ptr),
   check the word below the new break), with the area layout printed at the first mismatch. */
#include <stdio.h>
#include <stdint.h>
#include <unistd.h>
#include <OS.h>
static void areas(void)
{
	ssize_t cookie = 0; area_info a;
	while (get_next_area_info(0, &cookie, &a) == B_OK)
		printf("  area %-32s %p-%p\n", a.name, a.address, (char*)a.address + a.size);
}
int main(void)
{
	const size_t pg = B_PAGE_SIZE;
	uint8_t *start = sbrk(0), *ptr = start;
	printf("start break %p\n", start);
	for (int round = 0; round < 20000; round++) {
		for (int i = 0; i < 7; i++) {
			uint8_t *old = sbrk(pg);
			if (old == (void*)-1) { printf("round %d: sbrk(+) failed at %p\n", round, ptr); areas(); return 2; }
			if (old != ptr) { printf("round %d: sbrk returned %p, expected %p\n", round, old, ptr); ptr = old; }
			ptr += pg;
			uintptr_t *t = (uintptr_t*)(ptr - sizeof(uintptr_t)); *t = (uintptr_t)t;
		}
		if (brk(ptr) < 0) { printf("round %d: brk(same %p) failed\n", round, ptr); return 2; }
		uint8_t *before = sbrk(0);
		if (sbrk(-(intptr_t)pg) == (void*)-1) { printf("round %d: sbrk(-) failed\n", round); return 2; }
		uint8_t *after = sbrk(0);
		ptr -= pg;
		if (brk(ptr) < 0) { printf("round %d: brk(%p) after shrink failed\n", round, ptr); return 2; }
		uintptr_t *t = (uintptr_t*)(ptr - sizeof(uintptr_t));
		if (*t != (uintptr_t)t) {
			printf("round %d: MISMATCH at %p: 0x%lx; break before shrink %p, after sbrk(-) %p, now %p\n",
				round, t, (unsigned long)*t, before, after, (uint8_t*)sbrk(0));
			areas(); return 1;
		}
	}
	printf("ok, 20000 rounds, break %p\n", (uint8_t*)sbrk(0));
	return 0;
}
