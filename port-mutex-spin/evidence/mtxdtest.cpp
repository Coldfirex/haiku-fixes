/*
 * Copyright 2026, Alan Shearer, <sakison@gmail.com>.
 * Distributed under the terms of the MIT License.
 *
 * TEST ONLY. open() of /dev/misc/mtxdtest: a real-time thread unlocks a mutex, which wakes a waiter of low priority that may
 * only use the same CPU, then destroys the mutex. Prints how long mutex_destroy() took, or STARVED when it needs > 5 s.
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
static mutex sLock;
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
	sWoken = sLock.woken;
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
