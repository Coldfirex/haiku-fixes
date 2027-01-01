/*
 * Copyright 2027, Alan Shearer.
 * Distributed under the terms of the MIT License.
 *
 * cftest swap|noswap|file COUNT: creates COUNT areas or files on a test kernel that makes
 * VMCache::Init() fail for threads named "cachefail". Every creation has to
 * fail with B_NO_MEMORY, and the free memory must not change.
 * The program itself must not be called "cachefail": its main thread would have
 * that name from the start, and the program could not even be loaded.
 */
#include <OS.h>
#include <errno.h>
#include <fcntl.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

int
main(int argc, char** argv)
{
	int noswap, file, fd, count, i, failed = 0, created = 0, other = 0;
	system_info before, after;
	area_id area;
	void* address;
	double diff;
	char name[64];

	if (argc < 3)
		return 2;
	if (strstr(argv[0], "cachefail") != NULL)
		return 3;
	noswap = strcmp(argv[1], "noswap") == 0;
	file = strcmp(argv[1], "file") == 0;
	count = atoi(argv[2]);

	get_system_info(&before);
	rename_thread(find_thread(NULL), "cachefail");
	for (i = 0; i < count; i++) {
		if (file) {
			sprintf(name, "cachefail-file-%d", i);
			fd = open(name, O_CREAT | O_EXCL | O_RDWR, 0644);
			if (fd >= 0) {
				created++;
				close(fd);
				unlink(name);
			} else if (errno == ENOMEM && access(name, F_OK) != 0)
				failed++;
			else
				other++;
			continue;
		}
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
