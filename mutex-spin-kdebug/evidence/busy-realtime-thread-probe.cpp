/* TEST ONLY. A busy priority 110 thread wakes a sleeping thread while hogs (90) fill all CPUs. When does the woken one run? */
#include <Drivers.h>
#include <KernelExport.h>
#include <lock.h>
#include <smp.h>
#include <string.h>

int32 api_version = B_CUR_DRIVER_API_VERSION;
static mutex sLock;
static sem_id sSem;
static int32 sStop, sGotCPU;
static bigtime_t sGotIt;

static status_t hog(void*)
{
	bigtime_t end = system_time() + 900000;
	while (atomic_get(&sStop) == 0 && system_time() < end)
		spin(5);
	return B_OK;
}

static status_t low(void*) { mutex_lock(&sLock); mutex_unlock(&sLock); return B_OK; }

static status_t high(void* useMutex)
{
	if (useMutex != NULL)
		mutex_lock(&sLock);
	else
		acquire_sem(sSem);
	sGotCPU = smp_get_current_cpu();
	sGotIt = system_time();
	if (useMutex != NULL)
		mutex_unlock(&sLock);
	return B_OK;
}

static bool probe(bool useMutex, int32 priority, int32 round)
{
	thread_id ids[66], lowID = -1, highID;
	system_info info;
	get_system_info(&info);
	int32 cpus = info.cpu_count < 64 ? info.cpu_count : 64, i;
	status_t status;
	sStop = 0; sGotIt = 0; sGotCPU = -1;
	mutex_init(&sLock, "probe");
	sSem = create_sem(0, "probe");
	int32 old = set_thread_priority(find_thread(NULL), 110);
	if (useMutex) {
		mutex_lock(&sLock);
		lowID = spawn_kernel_thread(low, "probe low", 5, NULL);
		resume_thread(lowID);
		snooze(30000);
	}
	highID = spawn_kernel_thread(high, "probe high", priority, useMutex ? &sLock : NULL);
	resume_thread(highID);
	snooze(30000);
	for (i = 0; i < cpus; i++) {
		ids[i] = spawn_kernel_thread(hog, "probe hog", 90, NULL);
		resume_thread(ids[i]);
	}
	snooze(5000);
	int32 myCPU = smp_get_current_cpu(), moved = 0;
	bigtime_t start = system_time();
	if (useMutex)
		mutex_unlock(&sLock);
	else
		release_sem(sSem);
	while (*(volatile bigtime_t*)&sGotIt == 0 && system_time() - start < 500000) {
		spin(5);
		if (useMutex) {
			mutex_lock(&sLock);
			spin(5);
			mutex_unlock(&sLock);
		}
		if (smp_get_current_cpu() != myCPU)
			moved++;
	}
	bool late = *(volatile bigtime_t*)&sGotIt == 0;
	if (late) {
		thread_info highInfo;
		memset(&highInfo, 0, sizeof(highInfo));
		get_thread_info(highID, &highInfo);
		bool queued = sLock.waiters != NULL;
		bigtime_t pause = system_time();
		snooze(2000);
		bigtime_t got = *(volatile bigtime_t*)&sGotIt;
		dprintf("PRB LATE %s prio %d round %d: state %d (1 running 2 ready 6 waiting), waiters queued %d, my cpu %d moved %d, "
			"after my 2 ms pause: %s %d us after it began, on cpu %d\n", useMutex ? "mutex" : "sem", (int)priority, (int)round,
			(int)highInfo.state, queued, (int)myCPU, (int)moved, got != 0 ? "ran" : "still not", (int)(got != 0 ? got - pause : 0),
			(int)sGotCPU);
	}
	atomic_set(&sStop, 1);
	for (i = 0; i < cpus; i++)
		wait_for_thread(ids[i], &status);
	wait_for_thread(highID, &status);
	if (lowID >= 0)
		wait_for_thread(lowID, &status);
	set_thread_priority(find_thread(NULL), old);
	mutex_destroy(&sLock);
	delete_sem(sSem);
	return late;
}

static status_t driver_open(const char*, uint32, void**)
{
	static const int32 kPriority[] = { 99, 115 };
	dprintf("PRB-BEGIN\n");
	for (int m = 0; m < 2; m++) {
		for (int p = 0; p < 2; p++) {
			int32 late = 0, n = 60;
			for (int32 i = 0; i < n; i++)
				late += probe(m == 1, kPriority[p], i);
			dprintf("PRB SUM %s prio %d: late %d of %d\n", m ? "mutex" : "sem", (int)kPriority[p], (int)late, (int)n);
		}
	}
	dprintf("PRB-END\n");
	return B_OK;
}

static status_t driver_close(void*) { return B_OK; }
static status_t driver_free(void*) { return B_OK; }
static status_t driver_control(void*, uint32, void*, size_t) { return B_DEV_INVALID_IOCTL; }
static status_t driver_read(void*, off_t, void*, size_t* length) { *length = 0; return B_OK; }
static status_t driver_write(void*, off_t, const void*, size_t* length) { *length = 0; return B_OK; }
static const char* sNames[] = { "misc/mtxhold", NULL };
static device_hooks sHooks = { driver_open, driver_close, driver_free, driver_control, driver_read, driver_write };
status_t init_hardware() { return B_OK; }
status_t init_driver() { return B_OK; }
void uninit_driver() {}
const char** publish_devices() { return sNames; }
device_hooks* find_device(const char*) { return &sHooks; }
