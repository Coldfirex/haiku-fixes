/*
 * Copyright 2027, Alan Shearer.
 * Distributed under the terms of the MIT License.
 *
 * TEST ONLY. open() of /dev/misc/mtxhold: threads share one mutex and hold it for 1 to 1000 us each time. MTXH lines: locks per
 * second, CPU time the threads used besides the time they worked, fewest and most locks of one thread, lost updates.
 * MTXT: the same with timeouts that end about when the mutex is released.
 */
#include <Drivers.h>
#include <KernelExport.h>
#include <lock.h>

#include <string.h>

int32 api_version = B_CUR_DRIVER_API_VERSION;
#ifdef MUTEX_TEST_COUNTERS
extern int32 gMutexTest[6];
#endif

static mutex sLock;
static int32 sHold, sTimeout, sThreads;
static int32 sOwner, sBroken;
static int64 sShared;
static bigtime_t sEnd;
struct result { int64 locks, timeouts; bigtime_t cpu; };
static result sResults[16];

static status_t
worker(void* data)
{
	result* r = (result*)data;
	while (system_time() < sEnd) {
		if (sTimeout == 0)
			mutex_lock(&sLock);
		else if (mutex_lock_with_timeout(&sLock, B_RELATIVE_TIMEOUT,
				sTimeout + r->timeouts % 40) != B_OK) {
			r->timeouts++;
			continue;
		}
		if (atomic_add(&sOwner, 1) != 0)
			atomic_add(&sBroken, 1);
		sShared++;
		spin(sHold);
		atomic_add(&sOwner, -1);
		mutex_unlock(&sLock);
		r->locks++;
		spin(5);
	}
	thread_info info;
	get_thread_info(find_thread(NULL), &info);
	r->cpu = info.kernel_time + info.user_time;
	return B_OK;
}

static void
run(int32 threads, int32 hold, int32 timeout)
{
	thread_id ids[16];
	sThreads = threads; sHold = hold; sTimeout = timeout;
	sOwner = sBroken = 0; sShared = 0;
	memset(sResults, 0, sizeof(sResults));
	mutex_init(&sLock, "mtxhold");
	bigtime_t start = system_time();
	sEnd = start + 1500000;
	int32 i;
	for (i = 0; i < threads; i++) {
		ids[i] = spawn_kernel_thread(worker, "mtxhold worker",
			B_NORMAL_PRIORITY, &sResults[i]);
		resume_thread(ids[i]);
	}
	int64 locks = 0, timeouts = 0, least = -1, most = 0;
	bigtime_t cpu = 0;
	for (i = 0; i < threads; i++) {
		status_t status;
		wait_for_thread(ids[i], &status);
		locks += sResults[i].locks;
		timeouts += sResults[i].timeouts;
		cpu += sResults[i].cpu;
		if (least < 0 || sResults[i].locks < least)
			least = sResults[i].locks;
		if (sResults[i].locks > most)
			most = sResults[i].locks;
	}
	bigtime_t time = system_time() - start;
	mutex_destroy(&sLock);
	dprintf("%s threads %d hold %d us: %d locks/s, extra cpu %d ms/s, "
		"thread %d..%d, timeouts %d, broken %d, lost %d\n",
		timeout != 0 ? "MTXT" : "MTXH", (int)threads, (int)hold,
		(int)(locks * 1000000 / time),
		(int)((cpu - locks * (hold + 5)) * 1000 / time), (int)least,
		(int)most, (int)timeouts, (int)sBroken, (int)(locks - sShared));
}

static status_t
driver_open(const char*, uint32, void**)
{
	static const int32 kHold[] = { 1, 10, 50, 200, 1000 };
	static const int32 kThreads[] = { 1, 2, 4, 8 };
	int32 h, t;
	for (h = 0; h < 5; h++) {
		for (t = 0; t < 4; t++)
			run(kThreads[t], kHold[h], 0);
	}
	run(4, 20, 10);
	run(8, 20, 30);
	run(4, 200, 180);
#ifdef MUTEX_TEST_COUNTERS
	dprintf("MTXC spun and got it %d, queued %d, woken %d, handed over %d, "
		"timeout after being woken %d, destroy waited %d\n",
		(int)gMutexTest[0], (int)gMutexTest[1], (int)gMutexTest[2],
		(int)gMutexTest[3], (int)gMutexTest[4], (int)gMutexTest[5]);
#endif
	dprintf("MTXH-END\n");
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

static const char* sNames[] = { "misc/mtxhold", NULL };
static device_hooks sHooks = { driver_open, driver_close, driver_free,
	driver_control, driver_read, driver_write };

status_t init_hardware() { return B_OK; }
status_t init_driver() { return B_OK; }
void uninit_driver() {}
const char** publish_devices() { return sNames; }
device_hooks* find_device(const char*) { return &sHooks; }
