/*
 * failcache <mode> <operation> <path> [<path2>]
 *
 * Runs one file operation while file_cache_create() or file_map_create()
 * fails. Needs a kernel with test-fail-cache.diff: it decides by the name of
 * the calling thread, so nothing else in the system is affected.
 *
 * mode:       off, cache (file_cache_create), map (file_map_create)
 * operation:  open, read, create (O_EXCL), opencreate (no O_EXCL), mkdir,
 *             symlink, link (<path> is the existing file, <path2> the new
 *             one), stat
 *
 * Prints OK or the name of the error. Exit code: 0 OK, 1 error, 2 usage.
 *
 * Do not name the program fcfail or fmfail: the first thread of a program has
 * the name of the program.
 */

#include <errno.h>
#include <fcntl.h>
#include <stdio.h>
#include <string.h>
#include <sys/stat.h>
#include <unistd.h>

#include <OS.h>


static char sBuffer[65536];


static int
usage(void)
{
	fprintf(stderr, "usage: failcache off|cache|map open|read|create|"
		"opencreate|mkdir|symlink|link|stat <path> [<path2>]\n");
	return 2;
}


static void
print_error(int error)
{
	if (error == ENOMEM)
		printf("ENOMEM\n");
	else if (error == ENOENT)
		printf("ENOENT\n");
	else if (error == EEXIST)
		printf("EEXIST\n");
	else if (error == EROFS)
		printf("EROFS\n");
	else if (error == B_UNSUPPORTED)
		printf("UNSUPPORTED\n");
	else if (error == B_NO_INIT)
		printf("NO_INIT\n");
	else
		printf("error 0x%x (%s)\n", (unsigned)error, strerror(error));
}


/* Returns 0 or -1, with errno set. */
static int
run(const char* operation, const char* path, const char* path2)
{
	struct stat st;
	ssize_t bytes = 0;
	int flags;
	int fd;
	int error;

	if (strcmp(operation, "stat") == 0)
		return lstat(path, &st);
	if (strcmp(operation, "mkdir") == 0)
		return mkdir(path, 0755);
	if (strcmp(operation, "symlink") == 0)
		return symlink("target", path);
	if (strcmp(operation, "link") == 0)
		return link(path, path2);

	flags = O_RDONLY;
	if (strcmp(operation, "create") == 0)
		flags = O_RDWR | O_CREAT | O_EXCL;
	else if (strcmp(operation, "opencreate") == 0)
		flags = O_RDWR | O_CREAT;

	fd = open(path, flags, 0644);
	if (fd < 0)
		return -1;

	if (strcmp(operation, "read") == 0) {
		do {
			bytes = read(fd, sBuffer, sizeof(sBuffer));
		} while (bytes > 0);
	}

	error = errno;
	close(fd);
	errno = error;
	return bytes < 0 ? -1 : 0;
}


int
main(int argc, char** argv)
{
	static const char* const kOperations[] = { "open", "read", "create",
		"opencreate", "mkdir", "symlink", "link", "stat", NULL };
	const char* name = NULL;
	const char* path2;
	int result;
	int error;
	int i;

	if (argc < 4)
		return usage();

	for (i = 0; kOperations[i] != NULL; i++) {
		if (strcmp(argv[2], kOperations[i]) == 0)
			break;
	}
	if (kOperations[i] == NULL)
		return usage();

	path2 = argc > 4 ? argv[4] : NULL;
	if (strcmp(argv[2], "link") == 0 && path2 == NULL)
		return usage();

	if (strcmp(argv[1], "cache") == 0)
		name = "fcfail";
	else if (strcmp(argv[1], "map") == 0)
		name = "fmfail";
	else if (strcmp(argv[1], "off") != 0)
		return usage();

	if (name != NULL && rename_thread(find_thread(NULL), name) != B_OK) {
		printf("rename_thread failed\n");
		return 2;
	}

	errno = 0;
	result = run(argv[2], argv[3], path2);
	error = errno;

	/* everything else runs with the switch off again */
	if (name != NULL)
		rename_thread(find_thread(NULL), "failcache");

	if (result == 0) {
		printf("OK\n");
		return 0;
	}

	print_error(error);
	return 1;
}
