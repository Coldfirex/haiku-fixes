/*
 * Copyright 2026, Alan Shearer, <sakison@gmail.com>.
 * Distributed under the terms of the MIT License.
 *
 * TEST ONLY. open() of /dev/misc/mtxdtest: a real-time thread unlocks a mutex, which wakes a waiter of low priority that may
 * only use the same CPU, then destroys the mutex. Prints how long mutex_destroy() took, or STARVED when it needs > 5 s.
 * Then (MTXS): the holder destroys a mutex while a thread on another CPU spins for it; that thread must get an error, LOST when
 * it is still asleep 3 s later. MTXR: the same with an rw_lock and a second writer; "met" counts the rounds in which
 * rw_lock_destroy() was called while the lock had a counted spinner (always 0 on the old kernel, which doesn't count them).
 */
#include <Drivers.h>
#include <KernelExport.h>
#include <cpu.h>
#include <kscheduler.h>
#include <lock.h>
#include <smp.h>
#include <thread.h>
#include <thread_types.h>

int32 api_version = B_CUR_DRIVER_API_VERSION;
static mutex sLock, sLock2;
static volatile int32 sSpinResult, sSpinCount;
static sem_id sLocked, sDone;
static int32 sWaiterCPU, sDestroyerCPU, sWoken, sWaiterResult;
static bigtime_t sTime;

static status_t
waiter(void*)
{
	status_t result = mutex_lock(&sLock);
	sWaiterCPU = smp_get_current_cpu();
	sWaiterResult = result;
	release_sem(sDone);
	return B_OK;
}

static status_t
destroyer(void*)
{
	mutex_lock(&sLock);
	release_sem(sLocked);
	snooze(300000);
	sDestroyerCPU = smp_get_current_cpu();
	mutex_unlock(&sLock);
#if !KDEBUG
	sWoken = -atomic_get(&sLock.count);
#endif
	bigtime_t start = system_time();
	mutex_destroy(&sLock);
	sTime = system_time() - start;
	release_sem(sDone);
	return B_OK;
}

static thread_id
start(thread_func function, const char* name, int32 priority, int32 cpu)
{
	thread_id id = spawn_kernel_thread(function, name, priority, NULL);
	if (id < 0)
		return id;
	CPUSet mask;
	mask.SetBit(cpu);
	Thread* thread = Thread::Get(id);
	scheduler_set_thread_affinity(thread, mask);
	thread->ReleaseReference();
	resume_thread(id);
	return id;
}

static status_t
spinner(void*)
{
	acquire_sem(sLocked);
	sSpinResult = mutex_lock(&sLock2);
	release_sem(sDone);
	return B_OK;
}

static status_t
spin_destroyer(void*)
{
	mutex_lock(&sLock2);
	release_sem(sLocked);
#if !KDEBUG
	// running all the time, so that the other thread spins
	bigtime_t start = system_time();
	while (atomic_get(&sLock2.count) != -2 && system_time() - start < 1000000)
		cpu_pause();
	sSpinCount = atomic_get(&sLock2.count);
	start = system_time();
	mutex_destroy(&sLock2);
	sTime = system_time() - start;
#endif
	release_sem(sDone);
	return B_OK;
}

static void
spin_test()
{
	for (int32 round = 1; round <= 200; round++) {
		sLocked = create_sem(0, "mtxs locked");
		sDone = create_sem(0, "mtxs done");
		sSpinResult = 1;
		sSpinCount = 0;
		sTime = -1;
		mutex_init(&sLock2, "mtxs test");
		start(spinner, "mtxs spinner", 110, 0);
		snooze(2000);
		start(spin_destroyer, "mtxs destroyer", 110, 1);
		bool lost = acquire_sem_etc(sDone, 2, B_RELATIVE_TIMEOUT, 3000000)
			!= B_OK;
		if (lost || round % 20 == 0 || sSpinCount != -2
			|| sSpinResult != B_ERROR) {
			dprintf("MTXS round %d: %s, count %d, destroy took %d us, "
				"spinner result %d\n", (int)round, lost ? "LOST" : "ok",
				(int)sSpinCount, (int)sTime, (int)sSpinResult);
		}
		delete_sem(sLocked);
		delete_sem(sDone);
		if (lost)
			break;
	}
}

static rw_lock sRWLock;
static vint32 sGo;
static bigtime_t sDestroyed;
static bigtime_t sWriterBack;

static status_t
rw_spinner(void*)
{
	acquire_sem(sLocked);
	sGo = 1;
	sSpinResult = rw_lock_write_lock(&sRWLock);
	sWriterBack = system_time();
	release_sem(sDone);
	return B_OK;
}

static status_t
rw_destroyer(void*)
{
	rw_lock_write_lock(&sRWLock);
	release_sem(sLocked);
	bigtime_t start = system_time();
	while (sGo == 0 && system_time() - start < 1000000)
		cpu_pause();
	start = system_time();
	while (system_time() - start < 5)
		cpu_pause();
	sSpinCount = atomic_get((int32*)&sRWLock.flags) >> 8;
	start = system_time();
	rw_lock_destroy(&sRWLock);
	// the memory is used for something else now: whoever still takes the
	// spinlock has to wait for 20 ms
	atomic_set(&sRWLock.lock.lock, 1);
	sDestroyed = system_time();
	sTime = sDestroyed - start;
	while (system_time() - sDestroyed < 20000)
		cpu_pause();
	atomic_set(&sRWLock.lock.lock, 0);
	release_sem(sDone);
	return B_OK;
}

static void
rw_spin_test()
{
	int32 met = 0;
	int32 touched = 0;
	for (int32 round = 1; round <= 200; round++) {
		sLocked = create_sem(0, "mtxr locked");
		sDone = create_sem(0, "mtxr done");
		sSpinResult = 1;
		sSpinCount = 0;
		sGo = 0;
		sTime = -1;
		rw_lock_init(&sRWLock, "mtxr test");
		start(rw_spinner, "mtxr spinner", 110, 0);
		snooze(2000);
		start(rw_destroyer, "mtxr destroyer", 110, 1);
		bool lost = acquire_sem_etc(sDone, 2, B_RELATIVE_TIMEOUT, 3000000)
			!= B_OK;
		if (sSpinCount == 1)
			met++;
		if (!lost && sWriterBack - sDestroyed > 15000)
			touched++;
		if (lost || round % 40 == 0 || sSpinResult != B_ERROR) {
			dprintf("MTXR round %d: %s, met %d, touched %d, destroy took %d us, "
				"writer result %d\n", (int)round, lost ? "LOST" : "ok",
				(int)met, (int)touched, (int)sTime, (int)sSpinResult);
		}
		delete_sem(sLocked);
		delete_sem(sDone);
		if (lost)
			break;
	}
}

static status_t
master(void*)
{
	for (int32 round = 1; round <= 20; round++) {
		sLocked = create_sem(0, "mtxd locked");
		sDone = create_sem(0, "mtxd done");
		sWaiterCPU = sDestroyerCPU = sWoken = -1;
		sTime = -1;
		mutex_init(&sLock, "mtxd test");
		start(destroyer, "mtxd destroyer", 110, 1);
		acquire_sem(sLocked);
		thread_id low = start(waiter, "mtxd waiter", 5, 1);
		bool starved = acquire_sem_etc(sDone, 2, B_RELATIVE_TIMEOUT, 5000000)
			!= B_OK;
		if (starved) {
			dprintf("MTXD round %d: STARVED, mutex_destroy() not done after "
				"5 s (woken %d)\n", (int)round, (int)sWoken);
			set_thread_priority(low, 119);
			acquire_sem_etc(sDone, 2, B_RELATIVE_TIMEOUT, 5000000);
		}
		dprintf("MTXD round %d: destroy took %d us, woken %d, cpu %d/%d, "
			"waiter result %d\n", (int)round, (int)sTime, (int)sWoken,
			(int)sDestroyerCPU, (int)sWaiterCPU, (int)sWaiterResult);
		delete_sem(sLocked);
		delete_sem(sDone);
		if (starved)
			break;
	}
	spin_test();
	rw_spin_test();
	dprintf("MTXD-END\n");
	return B_OK;
}

static status_t
driver_open(const char*, uint32, void**)
{
	status_t result;
	return wait_for_thread(start(master, "mtxd master", 115, 0), &result);
}

static status_t driver_close(void*) { return B_OK; }
static status_t driver_free(void*) { return B_OK; }
static status_t driver_control(void*, uint32, void*, size_t)
	{ return B_DEV_INVALID_IOCTL; }
static status_t driver_read(void*, off_t, void*, size_t* length)
	{ *length = 0; return B_OK; }
static status_t driver_write(void*, off_t, const void*, size_t* length)
	{ *length = 0; return B_OK; }

static const char* sNames[] = { "misc/mtxdtest", NULL };
static device_hooks sHooks = { driver_open, driver_close, driver_free,
	driver_control, driver_read, driver_write };

status_t init_hardware() { return B_OK; }
status_t init_driver() { return B_OK; }
void uninit_driver() {}
const char** publish_devices() { return sNames; }
device_hooks* find_device(const char*) { return &sHooks; }
