/*
 * crm: deleted, still open nodes that are closed during a BFS check.
 *
 * crm step <dir> <file|attr|dir|attrdir> <count> <before|during|after>
 *		<check|repair>
 *	Does what checkfs does (the same ioctls), but closes the deleted nodes
 *	at a fixed point:
 *	before	before the check starts (control)
 *	during	after the check has started, before it visits the first node
 *	after	after the check has stopped (control)
 *
 * crm race <dir> <blockers> <victims> <threshold in us> <check|repair>
 *	Runs the real checkfs, and closes the victims as soon as a change to the
 *	volume waits longer than the threshold, that is, once the check has
 *	locked the journal. The victims are deleted first, so they are visited
 *	after all the blockers. The window can still be missed.
 *
 * <dir> must be the root of a scratch BFS volume.
 * Build: gcc -O2 -o crm crm.c		(C89 declarations, for gcc 2.95 as well)
 */
#include <OS.h>
#include <StorageDefs.h>
#include <SupportDefs.h>
#include <TypeConstants.h>
#include <dirent.h>
#include <errno.h>
#include <fcntl.h>
#include <fs_attr.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/resource.h>
#include <sys/stat.h>
#include <sys/wait.h>
#include <unistd.h>

/* from src/add-ons/kernel/file_systems/bfs/bfs_control.h */
#define BFS_IOCTL_START_CHECKING	14201
#define BFS_IOCTL_STOP_CHECKING		14202
#define BFS_IOCTL_CHECK_NEXT_NODE	14203
#define BFS_IOCTL_CHECK_MAGIC		'BChk'

struct check_control {
	uint32		magic;
	uint32		pass;
	uint32		flags;
	char		name[B_FILE_NAME_LENGTH];
	ino_t		inode;
	uint32		mode;
	uint32		errors;
	struct {
		uint64	missing;
		uint64	already_set;
		uint64	freed;

		uint64	direct_block_runs;
		uint64	indirect_block_runs;
		uint64	indirect_array_blocks;
		uint64	double_indirect_block_runs;
		uint64	double_indirect_array_blocks;
		uint64	blocks_in_direct;
		uint64	blocks_in_indirect;
		uint64	blocks_in_double_indirect;
		uint64	partial_block_runs;
		uint32	block_size;
	} stats;
	status_t	status;
};

#define ALL_FIX_FLAGS	(1 | 2 | 4 | 8 | 16)
#define MAX_NODES		8000

static int sFDs[MAX_NODES];
static DIR* sDirs[MAX_NODES];
static char sBuffer[65536];

static volatile int32 sProbeRound;
static volatile int32 sProbeWaiting;
static volatile int32 sProbeStop;
static int sProbeFD;


static void
die(const char* what)
{
	printf("CRM FAILED: %s: %s\n", what, strerror(errno));
	exit(2);
}


static int
create_file(const char* path, size_t size)
{
	int fd = open(path, O_RDWR | O_CREAT | O_EXCL | O_CLOEXEC, 0644);
	if (fd < 0)
		die(path);
	if (write(fd, sBuffer, size) != (ssize_t)size)
		die("write");
	return fd;
}


/* leaves one deleted, but open node */
static void
make_node(const char* dir, const char* kind, int i)
{
	char path[1024];
	sprintf(path, "%s/crm-%s-%d", dir, kind, i);
	sFDs[i] = -1;
	sDirs[i] = NULL;

	if (strcmp(kind, "dir") == 0) {
		if (mkdir(path, 0755) != 0)
			die("mkdir");
		sDirs[i] = opendir(path);
		if (sDirs[i] == NULL)
			die("opendir");
		if (rmdir(path) != 0)
			die("rmdir");
		return;
	}

	sFDs[i] = create_file(path, sizeof(sBuffer));
	if (strcmp(kind, "file") != 0) {
		/* too large for the inode, needs an attribute directory */
		if (fs_write_attr(sFDs[i], "crm:big", B_RAW_TYPE, 0, sBuffer, 16384)
				!= 16384)
			die("fs_write_attr");
	}

	if (strcmp(kind, "attrdir") == 0) {
		/* The file stays, only its attribute directory is deleted. The
		 * directory is opened when the iteration gets to it. */
		int found = 0;
		struct dirent* entry;
		sDirs[i] = fs_fopen_attr_dir(sFDs[i]);
		if (sDirs[i] == NULL)
			die("fs_fopen_attr_dir");
		while ((entry = fs_read_attr_dir(sDirs[i])) != NULL) {
			if (strcmp(entry->d_name, "crm:big") == 0)
				found = 1;
		}
		if (!found)
			die("attribute not found");
		if (fs_remove_attr(sFDs[i], "crm:big") != 0)
			die("fs_remove_attr");
	} else if (unlink(path) != 0)
		die("unlink");
}


static void
close_node(const char* kind, int i)
{
	if (sDirs[i] != NULL) {
		if (strcmp(kind, "attrdir") == 0)
			fs_close_attr_dir(sDirs[i]);
		else
			closedir(sDirs[i]);
		sDirs[i] = NULL;
	}
	if (sFDs[i] >= 0) {
		/* the file of a removed attribute directory stays open until exit:
		 * closing it could wait for the check */
		if (strcmp(kind, "attrdir") != 0)
			close(sFDs[i]);
	}
}


static int
step(char** args)
{
	const char* dir = args[0];
	const char* kind = args[1];
	int count = atoi(args[2]);
	const char* when = args[3];
	int repair = strcmp(args[4], "repair") == 0;
	struct check_control control;
	unsigned long nodes = 0, bad = 0;
	int i, fd;

	if (count < 1 || count > MAX_NODES)
		die("count");
	for (i = 0; i < count; i++)
		make_node(dir, kind, i);
	sync();

	fd = open(dir, O_RDONLY | O_CLOEXEC);
	if (fd < 0)
		die("open volume");

	if (strcmp(when, "before") == 0) {
		for (i = 0; i < count; i++)
			close_node(kind, i);
		snooze(2000000);
			/* the kernel deletes them in a thread of its own */
	}

	memset(&control, 0, sizeof(control));
	control.magic = BFS_IOCTL_CHECK_MAGIC;
	control.flags = repair ? ALL_FIX_FLAGS : 0;
	if (ioctl(fd, BFS_IOCTL_START_CHECKING, &control, sizeof(control)) < 0)
		die("start checking");

	/* no output until the check has stopped */
	if (strcmp(when, "during") == 0) {
		for (i = 0; i < count; i++)
			close_node(kind, i);
	}

	while (ioctl(fd, BFS_IOCTL_CHECK_NEXT_NODE, &control, sizeof(control))
			== 0) {
		nodes++;
		if (control.errors != 0)
			bad++;
	}

	if (ioctl(fd, BFS_IOCTL_STOP_CHECKING, &control, sizeof(control)) != 0)
		die("stop checking");

	if (strcmp(when, "after") == 0) {
		for (i = 0; i < count; i++)
			close_node(kind, i);
	}
	close(fd);

	printf("STEP nodes %lu, with errors %lu, not allocated %llu, already set "
		"%llu, could be freed %llu%s, status %s\n", nodes, bad,
		(unsigned long long)control.stats.missing,
		(unsigned long long)control.stats.already_set,
		(unsigned long long)control.stats.freed,
		(control.errors & 128) != 0 ? " (used blocks too low)" : "",
			/* BFS_USED_BLOCKS_TOO_LOW, only in the pending-frees change */
		control.status == B_ENTRY_NOT_FOUND
			? "complete" : strerror(control.status));
	return 0;
}


static status_t
probe(void* unused)
{
	(void)unused;
	while (!sProbeStop) {
		sProbeRound++;
		sProbeWaiting = 1;
		fchmod(sProbeFD, (sProbeRound & 1) != 0 ? 0600 : 0644);
		sProbeWaiting = 0;
		snooze(200);
	}
	return B_OK;
}


static int
race(char** args)
{
	const char* dir = args[0];
	int blockers = atoi(args[1]);
	int victims = atoi(args[2]);
	bigtime_t threshold = atoi(args[3]);
	int repair = strcmp(args[4], "repair") == 0;
	struct rlimit limit;
	char path[1024];
	bigtime_t since, start, closeStart = 0, closeEnd = 0;
	int32 round;
	int i, status = 0, done = 0, count = blockers + victims;
	thread_id thread;
	pid_t child;

	if (blockers < 0 || victims < 1 || count > MAX_NODES)
		die("count");
	limit.rlim_cur = limit.rlim_max = 8192;
	if (setrlimit(RLIMIT_NOFILE, &limit) != 0)
		die("setrlimit");

	/* the victims come first: the last one deleted is visited first */
	for (i = 0; i < count; i++) {
		sprintf(path, "%s/crm-race-%d", dir, i);
		sFDs[i] = create_file(path, i < victims ? sizeof(sBuffer) : 0);
			/* empty: an open file would keep its preallocated blocks */
	}
	for (i = 0; i < count; i++) {
		sprintf(path, "%s/crm-race-%d", dir, i);
		if (unlink(path) != 0)
			die("unlink");
	}
	sprintf(path, "%s/crm-probe", dir);
	sProbeFD = create_file(path, 1);
	sync();

	fflush(stdout);
	child = fork();
	if (child < 0)
		die("fork");
	if (child == 0) {
		if (repair)
			execlp("checkfs", "checkfs", dir, (char*)NULL);
		else
			execlp("checkfs", "checkfs", "-c", dir, (char*)NULL);
		_exit(127);
	}

	thread = spawn_thread(probe, "crm probe", B_NORMAL_PRIORITY, NULL);
	if (thread < 0 || resume_thread(thread) != B_OK)
		die("spawn_thread");

	start = since = system_time();
	round = -1;
	while (system_time() - start < 60000000LL) {
		if (waitpid(child, &status, WNOHANG) == child) {
			done = 1;
			break;
		}
		if (!sProbeWaiting || sProbeRound != round) {
			round = sProbeRound;
			since = system_time();
		} else if (system_time() - since > threshold) {
			closeStart = system_time();
			for (i = 0; i < victims; i++)
				close(sFDs[i]);
			closeEnd = system_time();
			break;
		}
		snooze(100);
	}

	if (!done && waitpid(child, &status, 0) != child)
		die("waitpid");
	sProbeStop = 1;
	{
		status_t result;
		wait_for_thread(thread, &result);
	}

	printf("RACE victims %s, closing took %ld us, check ended %ld us after "
		"it, checkfs exit status %d\n",
		closeStart != 0 ? "closed" : "NOT closed",
		(long)(closeEnd - closeStart),
		closeStart != 0 ? (long)(system_time() - closeEnd) : 0L,
		WIFEXITED(status) ? WEXITSTATUS(status) : -1);
	return closeStart != 0 ? 0 : 3;
		/* the rest is closed on exit */
}


int
main(int argc, char** argv)
{
	memset(sBuffer, 'c', sizeof(sBuffer));
	if (argc == 7 && strcmp(argv[1], "step") == 0)
		return step(argv + 2);
	if (argc == 7 && strcmp(argv[1], "race") == 0)
		return race(argv + 2);
	fprintf(stderr, "usage: see the top of crm.c\n");
	return 1;
}
