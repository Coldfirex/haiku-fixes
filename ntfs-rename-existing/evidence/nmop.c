/*
 * nmop fail|init|off|evict|slow|load|source|sourceload|link|dos|failrm create|mkdir|unlink|rmdir|rename <path> [<path2>]
 *
 * Runs one operation while the ntfs driver gets no memory for a node's name.
 * Needs the test-only change that looks at the name of the calling thread.
 * With "evict" the file that goes away (the last path) is open, and another
 * thread closes it, evicts its node and takes a second for that, while this
 * one runs the operation. With "load" the node is evicted first, and the other
 * thread is loading it again meanwhile. The time in ms is written to the file "ms".
 * "source" and "sourceload" do the same with the first path, the file that is
 * renamed.
 * "slow" is like "evict", but evicting takes 60 seconds.
 * "link" with "rename" makes a hard link instead.
 * "dos" with "rename" gives the file a second, short name instead.
 * "failrm" with "unlink": the driver doesn't remove the name, and returns EIO.
 * Prints OK or the error.
 */
#include <errno.h>
#include <fcntl.h>
#include <stdio.h>
#include <string.h>
#include <sys/stat.h>
#include <unistd.h>

#include <OS.h>


static int sFile = -1;


static int32
evict(void* data)
{
	(void)data;
	close(sFile);
	return 0;
}


static int32
load(void* data)
{
	int fd = open((const char*)data, O_RDONLY);
	snooze(200000);
	if (fd >= 0)
		close(fd);
	return 0;
}


int
main(int argc, char** argv)
{
	int result = -1;
	int error;
	int fd;
	bigtime_t start = 0;
	thread_id evicter = -1;
	const char* busy = argv[argc - 1];

	if (argc < 4) {
		fprintf(stderr, "usage: nmop fail|init|off|evict|slow|load|source|sourceload|link|dos|failrm create|mkdir|unlink|rmdir|rename path [path2]\n");
		return 2;
	}
	if (strcmp(argv[1], "fail") == 0)
		rename_thread(find_thread(NULL), "nmfail");
	if (strcmp(argv[1], "init") == 0)
		rename_thread(find_thread(NULL), "nminit");
	if (strcmp(argv[1], "link") == 0)
		rename_thread(find_thread(NULL), "nmlink");
	if (strcmp(argv[1], "dos") == 0)
		rename_thread(find_thread(NULL), "nmdos");
	if (strcmp(argv[1], "failrm") == 0)
		rename_thread(find_thread(NULL), "nmfailrm");

	if (strcmp(argv[1], "evict") == 0 || strcmp(argv[1], "load") == 0
		|| strcmp(argv[1], "slow") == 0
		|| strncmp(argv[1], "source", 6) == 0) {
		if (strncmp(argv[1], "source", 6) == 0)
			busy = argv[3];
		sFile = open(busy, O_RDONLY);
		if (sFile < 0) {
			printf("cannot open\n");
			return 2;
		}
		evicter = spawn_thread(evict,
			strcmp(argv[1], "slow") == 0 ? "nmevictL" : "nmevict",
			B_NORMAL_PRIORITY, NULL);
		resume_thread(evicter);
		if (strstr(argv[1], "load") != NULL) {
			status_t status;
			wait_for_thread(evicter, &status);
			evicter = spawn_thread(load, "nmload", B_NORMAL_PRIORITY,
				(void*)busy);
			resume_thread(evicter);
		}
		snooze(300000);
		start = system_time();
	}

	errno = 0;
	if (strcmp(argv[2], "create") == 0) {
		fd = open(argv[3], O_RDWR | O_CREAT | O_EXCL, 0644);
		result = fd < 0 ? -1 : 0;
		error = errno;
		if (fd >= 0)
			close(fd);
		errno = error;
	} else if (strcmp(argv[2], "mkdir") == 0)
		result = mkdir(argv[3], 0755);
	else if (strcmp(argv[2], "unlink") == 0)
		result = unlink(argv[3]);
	else if (strcmp(argv[2], "rmdir") == 0)
		result = rmdir(argv[3]);
	else if (strcmp(argv[2], "rename") == 0 && argc > 4)
		result = rename(argv[3], argv[4]);
	else
		return 2;
	error = errno;
	if (evicter >= 0) {
		status_t status;
		FILE* ms = fopen("ms", "w");
		if (ms != NULL) {
			fprintf(ms, "%d\n", (int)((system_time() - start) / 1000));
			fclose(ms);
		}
		wait_for_thread(evicter, &status);
	}
	rename_thread(find_thread(NULL), "nmop");

	if (result == 0)
		printf("OK\n");
	else
		printf("%s\n", error == ENOMEM ? "ENOMEM" : strerror(error));
	return result == 0 ? 0 : 1;
}
