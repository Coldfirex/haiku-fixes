/*
 * Copyright 2026, Alan Shearer.
 * Distributed under the terms of the MIT License.
 *
 * mlockcow_check: what mlock()/munlock() return and do on each mapping
 * kind, so a kernel change to how mlock() wires pages can be compared:
 * private writable / private read-only file mappings, a shared file
 * mapping, anonymous memory, and anonymous memory in a forked child.
 * For the file mappings it also checks that the mapping still shows the
 * file's data, and that a write to a locked private mapping does not
 * reach the file.
 */

#include <errno.h>
#include <fcntl.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/mman.h>
#include <sys/wait.h>
#include <unistd.h>

#define PAGES 16

static long sPageSize;
static int sFailures;


static void
check(int ok, const char* what)
{
	printf("%-58s %s\n", what, ok ? "ok" : "FAIL");
	if (!ok)
		sFailures++;
}


static int
pattern_ok(const unsigned char* data, size_t size, unsigned char seed)
{
	size_t i;
	for (i = 0; i < size; i++) {
		if (data[i] != (unsigned char)(seed + i * 7))
			return 0;
	}
	return 1;
}


static void
file_mapping(int file, int prot, int flags, const char* name)
{
	size_t size = PAGES * sPageSize;
	char what[128];
	unsigned char* map = mmap(NULL, size, prot, flags, file, 0);
	if (map == MAP_FAILED) {
		snprintf(what, sizeof(what), "%s: mmap (%s)", name, strerror(errno));
		check(0, what);
		return;
	}

	int result = mlock(map, size);
	int error = errno;
	if ((flags & MAP_SHARED) != 0) {
		snprintf(what, sizeof(what), "%s: mlock() = %d (%s)", name, result,
			result == 0 ? "ok" : strerror(error));
		check(result == -1 && error == EINVAL, what);
			// unchanged: file caches can't be marked (PR 1088)
		munmap(map, size);
		return;
	}
	snprintf(what, sizeof(what), "%s: mlock() = %d%s%s", name, result,
		result == 0 ? "" : " ", result == 0 ? "" : strerror(error));
	check(result == 0, what);

	snprintf(what, sizeof(what), "%s: mapping shows the file's data", name);
	check(pattern_ok(map, size, 1), what);

	if ((prot & PROT_WRITE) != 0) {
		memset(map + sPageSize, 0xee, sPageSize);
		unsigned char page[65536];
		pread(file, page, sPageSize, sPageSize);
		int fileUnchanged = 1;
		long i;
		for (i = 0; i < sPageSize; i++) {
			if (page[i] != (unsigned char)(1 + (sPageSize + i) * 7))
				fileUnchanged = 0;
		}
		snprintf(what, sizeof(what), "%s: write to the mapping stays private",
			name);
		check(fileUnchanged, what);
	}

	snprintf(what, sizeof(what), "%s: munlock()", name);
	check(munlock(map, size) == 0, what);
	munmap(map, size);
}


int
main()
{
	sPageSize = sysconf(_SC_PAGESIZE);
	size_t size = PAGES * sPageSize;
	char path[64];
	snprintf(path, sizeof(path), "mlockcow_check.%d", (int)getpid());
	int file = open(path, O_CREAT | O_RDWR | O_TRUNC, 0600);
	if (file < 0) {
		perror("open");
		return 1;
	}
	unlink(path);
	unsigned char* data = malloc(size);
	size_t i;
	for (i = 0; i < size; i++)
		data[i] = (unsigned char)(1 + i * 7);
	write(file, data, size);
	free(data);

	file_mapping(file, PROT_READ | PROT_WRITE, MAP_PRIVATE, "private rw");
	file_mapping(file, PROT_READ, MAP_PRIVATE, "private ro");
	file_mapping(file, PROT_READ | PROT_WRITE, MAP_SHARED, "shared rw");

	unsigned char* anon = mmap(NULL, size, PROT_READ | PROT_WRITE,
		MAP_PRIVATE | MAP_ANONYMOUS, -1, 0);
	for (i = 0; i < size; i++)
		anon[i] = (unsigned char)(5 + i * 7);
	check(mlock(anon, size) == 0, "anonymous: mlock()");
	check(pattern_ok(anon, size, 5), "anonymous: data kept");
	check(munlock(anon, size) == 0, "anonymous: munlock()");

	// in a forked child the anonymous area is copy-on-write
	fflush(stdout);
	pid_t child = fork();
	if (child == 0) {
		int ok = mlock(anon, size) == 0 && pattern_ok(anon, size, 5);
		anon[0] = 0x42;
		ok = ok && munlock(anon, size) == 0;
		_exit(ok ? 0 : 1);
	}
	int status;
	waitpid(child, &status, 0);
	check(WIFEXITED(status) && WEXITSTATUS(status) == 0,
		"forked child: mlock()/munlock() of copy-on-write memory");
	check(anon[0] == 5, "forked child: its write stays in the child");

	printf("%s: %d failure(s)\n", sFailures == 0 ? "PASS" : "FAIL",
		sFailures);
	return sFailures == 0 ? 0 : 1;
}
