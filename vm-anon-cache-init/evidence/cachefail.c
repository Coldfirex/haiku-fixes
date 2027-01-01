/*
 * Copyright 2027, Alan Shearer.
 * Distributed under the terms of the MIT License.
 *
 * cachefail swap|noswap COUNT: creates COUNT areas on a test kernel that makes
 * VMCache::Init() fail for threads named "cachefail". Every creation has to
 * fail with B_NO_MEMORY, and the free memory must not change.
 */
#include <OS.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

int
main(int argc, char** argv)
{
	int noswap, count, i, failed = 0, created = 0, other = 0;
	system_info before, after;
	area_id area;
	void* address;
	double diff;

	if (argc < 3)
		return 2;
	noswap = strcmp(argv[1], "noswap") == 0;
	count = atoi(argv[2]);

	get_system_info(&before);
	rename_thread(find_thread(NULL), "cachefail");
	for (i = 0; i < count; i++) {
		area = create_area("cachefail area", &address, B_ANY_ADDRESS,
			4 * B_PAGE_SIZE, noswap ? B_FULL_LOCK : B_NO_LOCK,
			B_READ_AREA | B_WRITE_AREA);
		if (area == B_NO_MEMORY)
			failed++;
		else if (area < 0)
			other++;
		else {
			created++;
			delete_area(area);
		}
	}
	rename_thread(find_thread(NULL), "normal");
	get_system_info(&after);

	diff = ((double)after.free_memory - (double)before.free_memory) / 1024;
	printf("%s: %d no memory, %d other errors, %d created, free memory "
		"changed by %.0f KiB\n", argv[1], failed, other, created, diff);
	area = create_area("normal area", &address, B_ANY_ADDRESS, B_PAGE_SIZE,
		B_NO_LOCK, B_READ_AREA | B_WRITE_AREA);
	printf("%s: normal area afterwards: %s\n", argv[1],
		area >= 0 ? "ok" : strerror(area));
	if (area >= 0)
		delete_area(area);
	if (failed != count || area < 0 || diff > 65536 || diff < -65536) {
		printf("%s: FAILED\n", argv[1]);
		return 1;
	}
	printf("%s: passed\n", argv[1]);
	return 0;
}
