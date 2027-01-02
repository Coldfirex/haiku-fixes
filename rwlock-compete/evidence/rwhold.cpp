/*
 * Copyright 2027, Alan Shearer.
 * Distributed under the terms of the MIT License.
 *
 * TEST ONLY. open() of /dev/misc/rwhold: threads share one rw_lock. RWH lines: locks per second, fewest and most of one
 * thread, broken exclusion, lost updates. RWD: destroying a lock that others wait for.
 */
#include <fcntl.h>
#include <unistd.h>
#include <Drivers.h>
#include <KernelExport.h>
#include <lock.h>
#include <thread.h>

#include <stdlib.h>
#include <string.h>

int32 api_version = B_CUR_DRIVER_API_VERSION;

static rw_lock sLock;
static int32 sWritePercent, sHold, sTimed;
static int32 sWriters, sReaders, sBroken;
static int64 sShared;
static bigtime_t sEnd;
struct result { int64 writes, reads, timeouts; };
static result sResults[16];
static thread_id sIDs[16];

static status_t
worker(void* data)
{
	result* r = (result*)data;
	uint32 seed = (uint32)(r - sResults) * 7919 + 1;
	while (system_time() < sEnd) {
		seed = seed * 1103515245 + 12345;
		uint32 dice = (seed >> 16) % 100;
		if ((int32)dice < sWritePercent) {
			rw_lock_write_lock(&sLock);
			if (atomic_add(&sWriters, 1) != 0 || atomic_get(&sReaders) != 0)
				atomic_add(&sBroken, 1);
			if (dice % 4 == 0) {
				// nested, both ways
				rw_lock_write_lock(&sLock);
				rw_lock_read_lock(&sLock);
				rw_lock_read_unlock(&sLock);
				rw_lock_write_unlock(&sLock);
			}
			sShared++;
			spin(sHold);
			bool keepRead = dice % 4 == 1;
			if (keepRead)
				rw_lock_read_lock(&sLock);
			atomic_add(&sWriters, -1);
			if (keepRead) {
				// go on as a reader
				atomic_add(&sReaders, 1);
				rw_lock_write_unlock(&sLock);
				if (atomic_get(&sWriters) != 0)
					atomic_add(&sBroken, 1);
				atomic_add(&sReaders, -1);
				rw_lock_read_unlock(&sLock);
			} else
				rw_lock_write_unlock(&sLock);
			r->writes++;
		} else {
			if (sTimed != 0) {
				if (rw_lock_read_lock_with_timeout(&sLock, B_RELATIVE_TIMEOUT,
						sTimed + dice) != B_OK) {
					r->timeouts++;
					continue;
				}
			} else
				rw_lock_read_lock(&sLock);
			atomic_add(&sReaders, 1);
			if (atomic_get(&sWriters) != 0)
				atomic_add(&sBroken, 1);
			spin(sHold);
			atomic_add(&sReaders, -1);
			rw_lock_read_unlock(&sLock);
			r->reads++;
		}
		spin(2);
	}
	return B_OK;
}

static status_t
waker(void* data)
{
	// wakes the others for no reason
	int32 threads = (int32)(addr_t)data, i = 0;
	while (system_time() < sEnd) {
		Thread* thread = Thread::Get(sIDs[i++ % threads]);
		if (thread != NULL) {
			thread_unblock(thread, B_OK);
			thread->ReleaseReference();
		}
		spin(20);
	}
	return B_OK;
}

static void
run(int32 threads, int32 percent, int32 hold, int32 timed, bool wake)
{
	sWritePercent = percent; sHold = hold; sTimed = timed;
	sWriters = sReaders = sBroken = 0; sShared = 0;
	memset(sResults, 0, sizeof(sResults));
	rw_lock_init(&sLock, "rwhold");
	sEnd = system_time() + 1000000;
	int32 i;
	for (i = 0; i < threads; i++)
		sIDs[i] = spawn_kernel_thread(worker, "rwhold", 10, &sResults[i]);
	for (i = 0; i < threads; i++)
		resume_thread(sIDs[i]);
	thread_id wakerID = -1;
	if (wake) {
		wakerID = spawn_kernel_thread(waker, "rwwake", 10,
			(void*)(addr_t)threads);
		resume_thread(wakerID);
	}
	int64 writes = 0, reads = 0, timeouts = 0, least = -1, most = 0;
	status_t status;
	for (i = 0; i < threads; i++)
		wait_for_thread(sIDs[i], &status);
	if (wake)
		wait_for_thread(wakerID, &status);
	for (i = 0; i < threads; i++) {
		int64 sum = sResults[i].writes + sResults[i].reads;
		writes += sResults[i].writes; reads += sResults[i].reads;
		timeouts += sResults[i].timeouts;
		if (least < 0 || sum < least) least = sum;
		if (sum > most) most = sum;
	}
	dprintf("RWH %d threads, %d%% writes, hold %d us, timed %d, waker %d: "
		"%lld writes %lld reads, least %lld most %lld, timeouts %lld, "
		"broken %d, lost %lld, left count %#x flags %#x\n", (int)threads,
		(int)percent, (int)hold, (int)timed, wake, (long long)writes,
		(long long)reads, (long long)least, (long long)most,
		(long long)timeouts, (int)sBroken, (long long)(writes - sShared),
		(int)sLock.count, (int)sLock.flags);
	rw_lock_destroy(&sLock);
}

static bigtime_t sLongest;
static int32 sLowGot, sHogs, sHogLocks;

static status_t
hog(void*)
{
	while (system_time() < sEnd) {
		rw_lock_write_lock(&sLock);
		spin(1);
		rw_lock_write_unlock(&sLock);
		atomic_add(&sHogLocks, 1);
		spin(1);
	}
	atomic_add(&sHogs, -1);
	return B_OK;
}

static status_t
low(void*)
{
	while (system_time() < sEnd) {
		bigtime_t start = system_time();
		rw_lock_write_lock(&sLock);
		bigtime_t wait = system_time() - start;
		rw_lock_write_unlock(&sLock);
		if (wait > sLongest) sLongest = wait;
		sLowGot++;
		snooze(1000);
	}
	return B_OK;
}

// As many real-time threads as CPUs use the lock all the time, and one thread
// of low priority wants it, too.
static void
starve()
{
	system_info info;
	get_system_info(&info);
	int32 hogs = info.cpu_count;
	if (hogs > 15) hogs = 15;
	sLongest = 0; sLowGot = 0; sHogs = hogs; sHogLocks = 0;
	rw_lock_init(&sLock, "rwlow");
	sEnd = system_time() + 2000000;
	thread_id lowID = spawn_kernel_thread(low, "rwlow", 5, NULL);
	resume_thread(lowID);
	snooze(20000);
	int32 i;
	for (i = 0; i < hogs; i++) {
		sIDs[i] = spawn_kernel_thread(hog, "rwhog", 100, NULL);
		resume_thread(sIDs[i]);
	}
	status_t status;
	for (i = 0; i < hogs; i++)
		wait_for_thread(sIDs[i], &status);
	wait_for_thread(lowID, &status);
	dprintf("RWL %d real-time threads %d locks: low priority writer got it "
		"%d times, longest wait %lld us, left count %#x flags %#x\n",
		(int)hogs, (int)sHogLocks, (int)sLowGot, (long long)sLongest,
		(int)sLock.count, (int)sLock.flags);
	rw_lock_destroy(&sLock);
}

static int32 sGot, sGone;
static rw_lock* sDoomed;

static status_t
doomed(void* data)
{
	int32 kind = (int32)(addr_t)data % 3;
	status_t error = kind == 0 ? rw_lock_write_lock(sDoomed)
		: kind == 1 ? rw_lock_read_lock(sDoomed)
		: rw_lock_read_lock_with_timeout(sDoomed, B_RELATIVE_TIMEOUT, 3000000);
	if (error == B_OK) {
		atomic_add(&sGot, 1);
		if (kind == 0) rw_lock_write_unlock(sDoomed);
		else rw_lock_read_unlock(sDoomed);
	} else
		atomic_add(&sGone, 1);
	return B_OK;
}

static void
destroy()
{
	sGot = sGone = 0;
	for (int32 round = 0; round < 300; round++) {
		sDoomed = (rw_lock*)malloc(sizeof(rw_lock));
		rw_lock_init(sDoomed, "rwdoomed");
		rw_lock_write_lock(sDoomed);
		thread_id ids[6];
		int32 i;
		for (i = 0; i < 6; i++) {
			ids[i] = spawn_kernel_thread(doomed, "rwdoomed", 10,
				(void*)(addr_t)(round % 2 == 0 ? i : 0));
			resume_thread(ids[i]);
		}
		// all six have to be counted before the lock may go
		bigtime_t start = system_time();
		while (system_time() - start < 2000000) {
			int32 count = atomic_get(&sDoomed->count);
			if ((count & 0xffff) + (count >> 16) == 7)
				break;
			snooze(5);
		}
		if (round % 2 == 0) {
			// a reader is counted before it takes the spinlock: let it queue up
			snooze(10000);
		}
		if (round % 3 == 0) {
			// with a writer just woken to compete
			rw_lock_write_unlock(sDoomed);
			rw_lock_write_lock(sDoomed);
		}
		rw_lock_destroy(sDoomed);
		memset(sDoomed, 0xcc, sizeof(rw_lock));
		for (i = 0; i < 6; i++) {
			status_t status;
			wait_for_thread(ids[i], &status);
		}
		for (size_t b = 0; b < sizeof(rw_lock); b++) {
			if (((uint8*)sDoomed)[b] != 0xcc) {
				dprintf("RWD WROTE TO A DESTROYED LOCK, byte %d\n", (int)b);
				break;
			}
		}
		free(sDoomed);
	}
	dprintf("RWD 300 locks destroyed: %d got it before, %d were refused, "
		"expected sum 1800\n", (int)sGot, (int)sGone);
}

static status_t
driver_open(const char*, uint32, void**)
{
	// the kernel before the change panics in the timed part
	int untimed = open("/boot/home/at/untimed", O_RDONLY);
	if (untimed >= 0)
		close(untimed);
	static const int32 kThreads[] = { 1, 2, 4, 8 };
	static const int32 kPercent[] = { 100, 50, 10, 1 };
	static const int32 kHold[] = { 1, 20, 200 };
	for (int32 p = 0; p < 4; p++) {
		for (int32 h = 0; h < 3; h++) {
			for (int32 t = 0; t < 4; t++)
				run(kThreads[t], kPercent[p], kHold[h], 0, false);
		}
	}
	for (int32 i = 0; i < 3; i++)
		starve();
	if (untimed >= 0) {
		dprintf("RWH-END untimed\n");
		return B_OK;
	}
	for (int32 p = 1; p < 4; p++) {
		run(8, kPercent[p], 20, 10, false);
		run(8, kPercent[p], 20, 0, true);
		run(4, kPercent[p], 20, 60, true);
	}
	run(8, 100, 5, 0, true);
	destroy();
	dprintf("RWH-END\n");
	return B_OK;
}

static status_t driver_close(void*) { return B_OK; }
static status_t driver_free(void*) { return B_OK; }
static status_t driver_control(void*, uint32, void*, size_t)
	{ return B_DEV_INVALID_IOCTL; }
static status_t driver_read(void*, off_t, void*, size_t* length)
	{ *length = 0; return B_OK; }
static status_t driver_write(void*, off_t, const void*, size_t* length)
	{ *length = 0; return B_OK; }

static const char* sNames[] = { "misc/rwhold", NULL };
static device_hooks sHooks = { driver_open, driver_close, driver_free,
	driver_control, driver_read, driver_write };

status_t init_hardware() { return B_OK; }
status_t init_driver() { return B_OK; }
void uninit_driver() {}
const char** publish_devices() { return sNames; }
device_hooks* find_device(const char*) { return &sHooks; }
