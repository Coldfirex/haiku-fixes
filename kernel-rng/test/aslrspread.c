/*
 * aslrspread: prints the addresses ASLR chose in this process (stack, heap,
 * a libroot function, an anonymous mmap). Run it many times and count the
 * distinct values per column.
 */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/mman.h>

int
main()
{
	int local;
	void* heap = malloc(64);
	void* map = mmap(NULL, 4096, PROT_READ | PROT_WRITE,
		MAP_PRIVATE | MAP_ANONYMOUS, -1, 0);
	printf("%p %p %p %p\n", (void*)&local, heap, (void*)&strlen, map);
	return 0;
}
