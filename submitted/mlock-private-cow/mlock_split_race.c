/*
 * mlock_split_race SECONDS: stress for the window between the two locked
 * blocks of user_set_memory_swappable() (PR #1273 review). Thread A calls
 * mlock()/munlock() on a 64-page anonymous mapping; thread B keeps changing
 * the middle of it: unmap 8 pages (gap), map a shared file there (not
 * anonymous), map anonymous memory there again (area split in 3).
 * Pass: no panic, mlock()/munlock() return only 0, ENOMEM or EFAULT (gap), EINVAL
 * (file area), and a final mlock()/munlock() of the restored range works.
 * Which result a call gets depends on timing, so this cannot show the skipped
 * range itself; it checks that the second pass handles every shape safely.
 */
#include <errno.h>
#include <fcntl.h>
#include <pthread.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/mman.h>
#include <unistd.h>

#define PAGES 64
#define HOLE_START 24
#define HOLE_PAGES 8

static char* sBase;
static size_t sPage;
static int sFile;
static volatile int sStop;
static long sCalls, sOk, sNoMem, sInval, sOther;
static int sFirstOther;


static void*
locker(void* cookie)
{
	while (!sStop) {
		int rc = (sCalls & 1) == 0 ? mlock(sBase, PAGES * sPage)
			: munlock(sBase, PAGES * sPage);
		int e = rc == 0 ? 0 : errno;
		sCalls++;
		if (e == 0)
			sOk++;
		else if (e == ENOMEM || e == EFAULT)
			sNoMem++;
		else if (e == EINVAL)
			sInval++;
		else if (sOther++ == 0)
			sFirstOther = e;
	}
	return NULL;
}


static void*
changer(void* cookie)
{
	char* hole = sBase + HOLE_START * sPage;
	size_t size = HOLE_PAGES * sPage;
	long round = 0;
	while (!sStop) {
		munmap(hole, size);
		usleep(round % 7);
		if (mmap(hole, size, PROT_READ | PROT_WRITE, MAP_SHARED | MAP_FIXED,
				sFile, 0) == MAP_FAILED) {
			perror("mmap file");
			exit(2);
		}
		usleep(round % 5);
		if (mmap(hole, size, PROT_READ | PROT_WRITE,
				MAP_PRIVATE | MAP_ANONYMOUS | MAP_FIXED, -1, 0) == MAP_FAILED) {
			perror("mmap anon");
			exit(2);
		}
		memset(hole, 1, size);
		round++;
	}
	return NULL;
}


int
main(int argc, char** argv)
{
	int seconds = argc > 1 ? atoi(argv[1]) : 30;
	char path[] = "/tmp/mlock_split_raceXXXXXX";
	pthread_t a, b;
	int rc1, rc2;

	sPage = sysconf(_SC_PAGESIZE);
	sFile = mkstemp(path);
	if (sFile < 0 || ftruncate(sFile, HOLE_PAGES * sPage) != 0) {
		perror("file");
		return 2;
	}
	unlink(path);
	sBase = mmap(NULL, PAGES * sPage, PROT_READ | PROT_WRITE,
		MAP_PRIVATE | MAP_ANONYMOUS, -1, 0);
	if (sBase == MAP_FAILED) {
		perror("mmap");
		return 2;
	}
	memset(sBase, 1, PAGES * sPage);

	pthread_create(&a, NULL, locker, NULL);
	pthread_create(&b, NULL, changer, NULL);
	sleep(seconds);
	sStop = 1;
	pthread_join(a, NULL);
	pthread_join(b, NULL);

	/* the changer always ends with anonymous memory in the hole */
	rc1 = mlock(sBase, PAGES * sPage);
	rc2 = munlock(sBase, PAGES * sPage);

	printf("mlock_split_race: %ld calls: %ld ok, %ld ENOMEM/EFAULT, %ld EINVAL,"
		" %ld other", sCalls, sOk, sNoMem, sInval, sOther);
	if (sOther > 0)
		printf(" (first %s)", strerror(sFirstOther));
	printf("; final mlock %d munlock %d\n", rc1, rc2);
	return sOther == 0 && rc1 == 0 && rc2 == 0 ? 0 : 1;
}
