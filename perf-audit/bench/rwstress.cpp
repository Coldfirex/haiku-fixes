/* rwstress: correctness stress for libroot's rw_lock.
 * R reader threads and W writer threads hammer one lock for <secs> seconds.
 * Writers: check no reader or writer is inside, set a = b = new value,
 * sometimes nest a second write lock, sometimes take a read lock while
 * holding the write lock and release in either order.
 * Readers: check no writer is inside and a == b.
 * A signal thread interrupts random workers (SIGUSR1, handler does nothing)
 * so blocked waiters get B_INTERRUPTED and must keep waiting.
 * Any violation prints and exits 1. Usage: rwstress <readers> <writers> <secs>
 * Build: g++ -O2 -I<tree>/headers/private/shared -o rwstress rwstress.cpp */
#include <OS.h>
#include <locks.h>
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <unistd.h>

static rw_lock sLock = RW_LOCK_INITIALIZER("rwstress");
static int32 sReadersIn, sWritersIn;
static volatile int64 sA, sB;
static volatile bool sStop;
static int64 sReads[64], sWrites[64];
static thread_id sThreads[64];
static int sThreadCount;

static void fail(const char* what)
{
	fprintf(stderr, "FAIL: %s (readers in %d, writers in %d, a %lld, b %lld)\n", what,
		(int)sReadersIn, (int)sWritersIn, (long long)sA, (long long)sB);
	_exit(1);
		// _exit: exit() can block on locks the broken lock left held
}

static void spin(int n) { for (volatile int i = 0; i < n; i++) ; }

static void write_section(uint32& seed)
{
	if (atomic_add(&sWritersIn, 1) != 0) fail("two writers");
	if (sReadersIn != 0) fail("reader inside with writer");
	int64 v = sA + 1;
	sA = v; spin(seed % 50); sB = v;
	atomic_add(&sWritersIn, -1);
}

static status_t reader(void* arg)
{
	long index = (long)arg; int64 n = 0; uint32 seed = index * 7919 + 1;
	while (!sStop) {
		if (rw_lock_read_lock(&sLock) != B_OK) fail("read lock error");
		atomic_add(&sReadersIn, 1);
		if (sWritersIn != 0) fail("writer inside with reader");
		int64 a = sA; spin(seed % 30); int64 b = sB;
		if (a != b) fail("torn read");
		atomic_add(&sReadersIn, -1);
		if (rw_lock_read_unlock(&sLock) != B_OK) fail("read unlock error");
		seed = seed * 1103515245 + 12345;
		if ((seed >> 16) % 64 == 0) snooze(1 + (seed >> 8) % 50);
		else spin((seed >> 4) % 200);
		n++;
	}
	sReads[index] = n;
	return 0;
}

static status_t writer(void* arg)
{
	long index = (long)arg; int64 n = 0; uint32 seed = index * 104729 + 3;
	while (!sStop) {
		seed = seed * 1103515245 + 12345;
		int kind = (seed >> 16) % 4;
		if (rw_lock_write_lock(&sLock) != B_OK) fail("write lock error");
		if (sLock.holder != find_thread(NULL)) fail("holder not set");
		write_section(seed);
		if (kind == 1) {
			// nested write lock
			if (rw_lock_write_lock(&sLock) != B_OK) fail("nested write lock");
			write_section(seed);
			rw_lock_write_unlock(&sLock);
			if (sLock.holder != find_thread(NULL)) fail("lost lock after nested unlock");
			write_section(seed);
			rw_lock_write_unlock(&sLock);
		} else if (kind == 2) {
			// read lock while write locked, read unlock first
			if (rw_lock_read_lock(&sLock) != B_OK) fail("writer read lock");
			write_section(seed);
			rw_lock_read_unlock(&sLock);
			write_section(seed);
			rw_lock_write_unlock(&sLock);
		} else if (kind == 3) {
			// read lock while write locked, write unlock first: we stay a reader
			if (rw_lock_read_lock(&sLock) != B_OK) fail("writer read lock 2");
			rw_lock_write_unlock(&sLock);
			atomic_add(&sReadersIn, 1);
			if (sWritersIn != 0) fail("writer inside after downgrade");
			if (sA != sB) fail("torn read after downgrade");
			spin(seed % 100);
			atomic_add(&sReadersIn, -1);
			rw_lock_read_unlock(&sLock);
		} else
			rw_lock_write_unlock(&sLock);
		if ((seed >> 8) % 4 == 0) snooze(1 + (seed >> 12) % 200);
		else spin((seed >> 4) % 2000);
		n++;
	}
	sWrites[index] = n;
	return 0;
}

static void handler(int) {}

int main(int argc, char** argv)
{
	int readers = atoi(argv[1]), writers = atoi(argv[2]); double secs = atof(argv[3]);
	signal(SIGUSR1, handler);
	for (long i = 0; i < readers; i++)
		sThreads[sThreadCount++] = spawn_thread(reader, "r", B_NORMAL_PRIORITY, (void*)i);
	for (long i = 0; i < writers; i++)
		sThreads[sThreadCount++] = spawn_thread(writer, "w", B_NORMAL_PRIORITY, (void*)(long)(32 + i));
	for (int i = 0; i < sThreadCount; i++) resume_thread(sThreads[i]);
	bigtime_t end = system_time() + (bigtime_t)(secs * 1e6);
	int64 signals = 0; uint32 seed = 42;
	while (system_time() < end) {
		seed = seed * 1103515245 + 12345;
		send_signal(sThreads[(seed >> 16) % sThreadCount], SIGUSR1);
		signals++;
		snooze(200);
	}
	sStop = true;
	int64 reads = 0, writes = 0;
	for (int i = 0; i < sThreadCount; i++) { status_t r; wait_for_thread(sThreads[i], &r); }
	for (int i = 0; i < 64; i++) { reads += sReads[i]; writes += sWrites[i]; }
#ifdef RW_LOCK_WRITER_COUNT_BASE
	if (sLock.count != 0 || sLock.holder != -1 || sLock.waiters != NULL
		|| sLock.active_readers != 0 || sLock.pending_readers != 0)
		fail("lock not idle at the end");
#else
	if (sLock.reader_count != 0 || sLock.writer_count != 0 || sLock.holder != -1)
		fail("lock not idle at the end");
#endif
	if (sA != sB) fail("a != b at end");
	printf("rwstress readers %d writers %d: OK, %lld reads, %lld writes, %lld signals\n",
		readers, writers, (long long)reads, (long long)writes, (long long)signals);
	return 0;
}
