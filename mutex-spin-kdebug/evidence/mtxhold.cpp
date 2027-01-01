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

/* A thread of low priority is woken for the mutex, but realtime threads keep all CPUs busy. How long does a thread of higher
   priority, that sleeps behind it, wait while the mutex is locked and unlocked all the time? At most 500 ms are measured. */
static int32 sStop;
static bigtime_t sGotIt;

static status_t
hog(void*)
{
	bigtime_t end = system_time() + 700000;
	while (atomic_get(&sStop) == 0 && system_time() < end)
		spin(5);
	return B_OK;
}

static status_t
waiter(void* data)
{
	mutex_lock(&sLock);
	if (data != NULL)
		sGotIt = system_time();
	mutex_unlock(&sLock);
	return B_OK;
}

static void
starve(int32 priority)
{
	thread_id ids[2 + 64];
	system_info info;
	get_system_info(&info);
	int32 cpus = info.cpu_count < 64 ? info.cpu_count : 64, i;
	int32 locks = 0;
	sStop = 0; sGotIt = 0;
	mutex_init(&sLock, "mtxhold starve");
	int32 old = set_thread_priority(find_thread(NULL), 110);
	mutex_lock(&sLock);
	ids[0] = spawn_kernel_thread(waiter, "mtxhold low", 5, NULL);
	resume_thread(ids[0]);
	snooze(30000);
	ids[1] = spawn_kernel_thread(waiter, "mtxhold high", priority, &sLock);
	resume_thread(ids[1]);
	snooze(30000);
	for (i = 0; i < cpus; i++) {
		ids[2 + i] = spawn_kernel_thread(hog, "mtxhold hog", 90, NULL);
		resume_thread(ids[2 + i]);
	}
	snooze(5000);
	bigtime_t start = system_time();
	mutex_unlock(&sLock);
	while (*(volatile bigtime_t*)&sGotIt == 0
		&& system_time() - start < 500000) {
		spin(5);
		mutex_lock(&sLock);
		spin(5);
		mutex_unlock(&sLock);
		locks++;
	}
	bigtime_t got = sGotIt;
	atomic_set(&sStop, 1);
	for (i = 0; i < cpus + 2; i++) {
		status_t status;
		wait_for_thread(ids[i], &status);
	}
	set_thread_priority(find_thread(NULL), old);
	mutex_destroy(&sLock);
	dprintf("MTXS cpus %d, priority %d: high priority thread got the mutex after %d us, "
		"%d other locks%s\n", (int)cpus, (int)priority,
		(int)(got != 0 ? got - start : 500000), (int)locks,
		got != 0 ? "" : " (NOT WITHIN 500 ms)");
}

static status_t sTimed;

static status_t
timed_waiter(void*)
{
	sTimed = mutex_lock_with_timeout(&sLock, B_RELATIVE_TIMEOUT, 100000);
	sGotIt = system_time();
	if (sTimed == B_OK)
		mutex_unlock(&sLock);
	return B_OK;
}

/* As starve(), but the mutex is used only once more and is free from then on. The second waiter has a timeout of 100 ms. */
static void
last_unlock(int32 priority)
{
	thread_id ids[2 + 64], between = -1;
	system_info info;
	get_system_info(&info);
	int32 cpus = info.cpu_count < 64 ? info.cpu_count : 64, i;
	sStop = 0; sGotIt = 0;
	mutex_init(&sLock, "mtxhold last");
	int32 old = set_thread_priority(find_thread(NULL), 110);
	mutex_lock(&sLock);
	ids[0] = spawn_kernel_thread(waiter, "mtxhold low", 5, NULL);
	resume_thread(ids[0]);
	snooze(30000);
	if (priority > 1000) {
		between = spawn_kernel_thread(waiter, "mtxhold between", 99, NULL);
		resume_thread(between);
		snooze(30000);
	}
	ids[1] = spawn_kernel_thread(timed_waiter, "mtxhold timed", priority % 1000, NULL);
	resume_thread(ids[1]);
	snooze(30000);
	for (i = 0; i < cpus; i++) {
		ids[2 + i] = spawn_kernel_thread(hog, "mtxhold hog", 90, NULL);
		resume_thread(ids[2 + i]);
	}
	snooze(5000);
	bigtime_t start = system_time();
	mutex_unlock(&sLock);
	spin(5);
	mutex_lock(&sLock);
	spin(5);
	mutex_unlock(&sLock);
	snooze(150000);
	atomic_set(&sStop, 1);
	for (i = 0; i < cpus + 2; i++) {
		status_t status;
		wait_for_thread(ids[i], &status);
	}
	if (between >= 0) {
		status_t status;
		wait_for_thread(between, &status);
	}
	set_thread_priority(find_thread(NULL), old);
	mutex_destroy(&sLock);
	dprintf("MTXS last unlock, priority %d: %s after %d us\n", (int)priority,
		sTimed == B_OK ? "got it" : "TIMED OUT ON A FREE MUTEX",
		(int)(sGotIt - start));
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
	for (t = 0; t < 10; t++)
		starve(t < 5 ? 99 : 115);
	for (t = 0; t < 5; t++)
		last_unlock(99);
	for (t = 0; t < 5; t++)
		last_unlock(115);
	for (t = 0; t < 5; t++)
		last_unlock(1115);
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
